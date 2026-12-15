module Registration
  # Retires pending registrations that were cancelled or never reached their
  # deadline. The identity row, its policy evidence and the delivery history
  # are retained as audit evidence; the claimed address, the password digest
  # and the organization created by the abandoned attempt are not.
  #
  # Every caller locks the user row first. Resend and confirmation serialize on
  # the same row, so a retirement cannot race an activation, and a repeated
  # retirement is harmless.
  module Retirement
    BATCH_SIZE = 100
    # The submitted name is personal data for an account that was never
    # verified. Keep the row for audit and replace the stored value.
    RETIRED_NAME = "Retired registration"

    def self.expired(now = Time.current, limit: BATCH_SIZE)
      lifetime = Rails.configuration.x.registration.pending_lifetime_seconds.seconds
      User.where(registration_pending: true, registration_retired_at: nil)
        .where("created_at <= ?", now - lifetime)
        .order(:created_at, :id)
        .limit(limit)
    end

    def self.retire_expired(now = Time.current, limit: BATCH_SIZE)
      expired(now, limit: limit).map { |user| retire(user, now: now) }.tally
    end

    # Cancellation retires immediately; expiry retirement requires the deadline
    # to have passed. Returns :retired or :skipped and never raises for a stale
    # candidate that another worker already retired.
    def self.retire(user, now: Time.current, expired_only: true)
      user.with_lock(requires_new: true) do
        user.reload
        next :skipped if user.registration_retired? || !user.registration_pending?
        next :skipped if expired_only && !user.registration_pending_expired?(now)

        retire!(user, now)
        :retired
      end
    end

    def self.retire!(user, now)
      retired_email = "#{user.id}-#{SecureRandom.hex(16)}@#{User::RETIRED_REGISTRATION_DOMAIN}"
      # Delivery rows stay for audit and retry evidence but no longer carry the
      # submitted address, and every outstanding intent is revoked.
      user.registration_deliveries.update_all(email: retired_email, revoked_at: now, updated_at: now)
      user.update!(name: RETIRED_NAME, email: retired_email, encrypted_password: nil, registration_retired_at: now,
        registration_verification_failures: 0, registration_verification_window_at: nil)
      retire_organizations(user)
    end
    private_class_method :retire!

    def self.retire_organizations(user)
      user.memberships.includes(:organization).find_each do |membership|
        organization = membership.organization
        # A pending signup only ever creates a sole-owner organization, but a
        # shared organization must never lose its other members.
        shared = organization.memberships.where.not(id: membership.id).exists?

        membership.destroy!
        organization.destroy! unless shared
      end
    end
    private_class_method :retire_organizations
  end
end
