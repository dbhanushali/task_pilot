class RegistrationDelivery < ApplicationRecord
  belongs_to :user

  # Production drains the outbox on a schedule. Development has no scheduler.
  after_create_commit -> { RegistrationDeliveryJob.perform_later(id) }, if: -> { Rails.env.development? }

  scope :ready, ->(time) { where(delivered_at: nil, revoked_at: nil, available_at: ..time).where("expires_at > ?", time) }

  def self.issue!(user:, kind:)
    now = Time.current
    lifetime = kind == "verification" ? Rails.configuration.x.registration.expiry_seconds.seconds : 7.days
    create!(user: user, email: user.email, kind: kind, nonce: SecureRandom.hex(24),
      expires_at: now + lifetime, available_at: now, created_at: now)
  end

  def current_for?(account, time)
    revoked_at.nil? && expires_at > time && email == account.email &&
      !account.registration_pending_expired?(time) &&
      account.registration_pending? == (kind == "verification") &&
      (kind != "welcome" || account.confirmed?)
  end
end
