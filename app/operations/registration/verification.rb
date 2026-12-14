module Registration
  module Verification
    COOLDOWN = 60.seconds
    PASSWORD_ATTEMPTS = 5
    PASSWORD_WINDOW = 15.minutes

    def self.valid_resend_address?(email)
      email.is_a?(String) && email.ascii_only? &&
        email.bytesize <= TaskPilot::Identity::EmailAddress::MAX_LENGTH &&
        TaskPilot::Identity::EmailAddress::FORMAT.match?(email.strip) && !email.include?("\0")
    end

    def self.resend(email)
      return :accepted unless valid_resend_address?(email)
      return :delivery_unavailable unless Readiness.delivery_ready?

      if block_given?
        limit = yield
        return :unavailable if limit == :unavailable
        return :accepted if limit
      end

      User.transaction(requires_new: true) do
        canonical = TaskPilot::Identity::EmailAddress.canonical(email)
        expression = TaskPilot::Identity::EmailUniqueness::CANONICAL_SQL
        # Name the bind so Rails applies the email filter to SQL debug logs.
        bind = ActiveRecord::Relation::QueryAttribute.new("email", canonical, User.type_for_attribute("email"))
        user = User.where(Arel.sql(expression).eq(bind)).lock.first
        if user&.registration_pending? && user.password_digest.present?
          previous = RegistrationDelivery.where(user: user, kind: "verification").last
          now = Time.current
          if previous.nil? || previous.created_at <= now - COOLDOWN
            previous&.update!(revoked_at: now)
            RegistrationDelivery.issue!(user: user, kind: "verification")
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

        unless password_matches?(user, password)
          user.update!(registration_verification_failures: attempts + 1,
            registration_verification_window_at: attempts.zero? ? now : window)
          next :failed
        end

        next :failed unless PolicyEvidence.valid_for_activation?(user: user, time: now)

        delivery.update!(revoked_at: now)
        user.update!(registration_pending: false, email_verified_at: now,
          registration_verification_failures: 0, registration_verification_window_at: nil)
        RegistrationDelivery.issue!(user: user, kind: "welcome")
        :verified
      end
    end

    def self.cancel(token:)
      with_proof(token, :cancel, :accepted) do |user, delivery, now|
        retired_email = "#{user.id}-#{SecureRandom.hex(16)}@#{User::RETIRED_REGISTRATION_DOMAIN}"
        user.update!(email: retired_email, password_digest: nil)
        delivery.update!(revoked_at: now)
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
        next rejected unless delivery.current_for?(user, now) && user.password_digest.present? &&
          ActiveSupport::SecurityUtils.secure_compare(Token.for(delivery, purpose), token)

        yield user, delivery, now
      end
    end
    private_class_method :with_proof

    def self.password_matches?(user, password)
      password.is_a?(String) && password.valid_encoding? &&
        (password.encoding == Encoding::UTF_8 || password.ascii_only?) &&
        password.bytesize.between?(1, BCrypt::Engine::MAX_SECRET_BYTESIZE) && !password.include?("\0") &&
        BCrypt::Password.new(user.password_digest).is_password?(password)
    rescue BCrypt::Errors::InvalidHash
      false
    end
    private_class_method :password_matches?
  end
end
