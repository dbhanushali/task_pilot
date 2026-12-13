class RegistrationPolicyPublication < ApplicationRecord
  class Unavailable < StandardError; end

  attr_readonly :terms_version, :terms_text, :privacy_version, :privacy_text, :approved_at

  validates :terms_version, :terms_text, :privacy_version, :privacy_text, :approved_at, presence: true

  scope :approved, ->(time) { where(withdrawn_at: nil, approved_at: ..time) }

  def self.current!
    publication = approved(Time.current).where(current: true).lock("FOR SHARE").first
    return publication if publication&.valid?

    raise Unavailable, "Approved registration policy documents are unavailable"
  end

  def revision
    %("registration-policies-#{id}")
  end
end
