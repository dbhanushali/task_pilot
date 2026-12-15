module Registration
  module Verification
    COOLDOWN = 60.seconds
    PASSWORD_ATTEMPTS = 5
    PASSWORD_WINDOW = 15.minutes

    def self.resend(email, invalid: :accepted)
      address = TaskPilot::Identity::EmailAddress.parse(email).address
      return invalid unless address
      return :delivery_unavailable unless Readiness.delivery_ready?

      if block_given?
        limit = yield address
        return :unavailable if limit == :unavailable
        return :accepted if limit
      end

      User.transaction(requires_new: true) do
        canonical = TaskPilot::Identity::EmailAddress.canonical(address)
        expression = TaskPilot::Identity::EmailUniqueness::CANONICAL_SQL
        # Name the bind so Rails applies the email filter to SQL debug logs.
        bind = ActiveRecord::Relation::QueryAttribute.new("email", canonical, User.type_for_attribute("email"))
        user = User.where(Arel.sql(expression).eq(bind)).lock.first
        if user&.registration_pending? && user.encrypted_password.present?
          now = Time.current
          # A resend never extends an abandoned claim. Past the deadline the
          # request stays generic but retires the stale claim instead of
          # reissuing proof.
          next Retirement.retire(user, now: now) if user.registration_pending_expired?(now)

          previous = RegistrationDelivery.where(user: user, kind: "verification").last
          if previous.nil? || previous.created_at <= now - COOLDOWN
            previous&.update!(revoked_at: now)
            user.resend_confirmation_instructions
          end
        end
      end
      :accepted
    end

    def self.confirm(token:, password:)
      with_proof(token, :verify, :failed) do |user, delivery, now|
        window = user.registration_verification_window_at
        attempts = window && window > now - PASSWORD_WINDOW ? user.registration_verification_failures : 0
        next :failed if attempts >= PASSWORD_ATTEMPTS

        if block_given?
          limit = yield user.email
          next :unavailable if limit == :unavailable
          next :failed if limit
        end

        unless user.valid_password?(password)
          user.update!(registration_verification_failures: attempts + 1,
            registration_verification_window_at: attempts.zero? ? now : window)
          next :failed
        end

        next :failed unless PolicyEvidence.valid_for_activation?(user: user, time: now)

        user.assign_attributes(registration_pending: false, registration_verification_failures: 0,
          registration_verification_window_at: nil)
        next :failed unless user.confirm(ensure_valid: true)

        delivery.update!(revoked_at: now)
        RegistrationDelivery.issue!(user: user, kind: "welcome")
        :verified
      end
    end

    def self.cancel(token:)
      with_proof(token, :cancel, :accepted) do |user, _delivery, now|
        # The same retirement as an expired claim: revoke the outstanding proof,
        # drop the credentials and address, and release the abandoned
        # organization while keeping policy and delivery evidence.
        Retirement.retire(user, now: now, expired_only: false)
        :accepted
      end
    end

    def self.with_proof(token, purpose, rejected)
      nonce = Token.nonce(token)
      return rejected unless nonce

      delivery = RegistrationDelivery.find_by(nonce: nonce, kind: "verification")
      return rejected unless delivery

      user = delivery.user
      user.with_lock(requires_new: true) do
        now = Time.current
        delivery.reload
        next rejected unless delivery.current_for?(user, now) && user.encrypted_password.present? &&
          ActiveSupport::SecurityUtils.secure_compare(Token.for(delivery, purpose), token)

        yield user, delivery, now
      end
    end
    private_class_method :with_proof
  end
end
