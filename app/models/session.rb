require "useragent"

class Session < ApplicationRecord
  belongs_to :user

  MAX_AGE = 24.hours
  INACTIVITY_TIMEOUT = 30.minutes
  ACTIVITY_THROTTLE = 1.minute

  validates :token_digest, presence: true, uniqueness: true
  validates :expires_at, presence: true
  validates :last_activity_at, presence: true

  scope :active, ->(now = Time.current) {
    where(revoked_at: nil).where("expires_at > ?", now).where("last_activity_at > ?", now - INACTIVITY_TIMEOUT)
  }

  def self.digest(raw_token)
    Digest::SHA256.hexdigest(raw_token.to_s)
  end

  def self.create_for(user, request)
    raw_token = SecureRandom.urlsafe_base64(32)
    now = Time.current
    record = create!(
      user: user,
      token_digest: digest(raw_token),
      user_agent: request.user_agent,
      ip_address: request.remote_ip,
      created_at: now,
      last_activity_at: now,
      expires_at: now + MAX_AGE
    )
    [ record, raw_token ]
  end

  def self.find_active(id, raw_token, now = Time.current)
    record = find_by(id: id)
    return nil unless record
    return nil unless record.token_digest == digest(raw_token)
    return nil unless record.active?(now)

    record
  end

  def active?(now = Time.current)
    revoked_at.nil? && now < expires_at && now < last_activity_at + INACTIVITY_TIMEOUT
  end

  def expired?(now = Time.current)
    now >= expires_at || now >= last_activity_at + INACTIVITY_TIMEOUT
  end

  def revoke!(now = Time.current)
    update!(revoked_at: now) unless revoked_at.present?
  end

  def touch!(now = Time.current)
    return unless now - last_activity_at >= ACTIVITY_THROTTLE

    update_column(:last_activity_at, now)
  end

  def device_browser
    return "Unknown browser" if user_agent.blank?

    parsed.browser.presence || "Unknown browser"
  end

  def device_os
    return "Unknown operating system" if user_agent.blank?

    parsed.platform.presence || "Unknown operating system"
  end

  def device_name
    "#{device_browser} on #{device_os}"
  end

  private

  def parsed
    @parsed ||= UserAgent.parse(user_agent.to_s)
  end
end
