# frozen_string_literal: true

class AuditEvent < Audited::Audit
  RETENTION_PERIOD = 90.days

  belongs_to :actor, class_name: "User", foreign_key: :user_id, optional: true
  belongs_to :target_user, class_name: "User", foreign_key: :target_user_id, optional: true

  AuditLog = self
  SecurityEvent = self
  LoginEvent = self

  scope :recent, -> { order(created_at: :desc) }
  scope :expired, ->(now = Time.current) { where("expires_at IS NOT NULL AND expires_at <= ?", now) }
  scope :active, ->(now = Time.current) { where("expires_at IS NULL OR expires_at > ?", now) }
  scope :for_user, ->(user) { where(target_user_id: user.id) }

  def ip_address
    remote_address
  end

  def self.record!(attributes = {})
    attrs = attributes.to_h.symbolize_keys
    actor = attrs.delete(:actor)
    target_user = attrs.delete(:target_user)
    ip_address = attrs.delete(:ip_address)
    occurred_at = attrs.delete(:occurred_at)
    retention = attrs.delete(:retention) || RETENTION_PERIOD
    metadata = attrs.delete(:metadata)
    category = attrs.delete(:category) || "security"
    result = attrs.delete(:result) || "success"
    request_id = attrs.delete(:request_id)
    user_agent = attrs.delete(:user_agent)

    create!(
      action: attrs.delete(:action),
      category: category,
      result: result,
      user: actor,
      auditable: target_user.is_a?(User) ? target_user : nil,
      target_user_id: target_user.is_a?(User) ? target_user.id : nil,
      remote_address: ip_address,
      user_agent: user_agent,
      request_uuid: request_id,
      metadata: metadata || {},
      audited_changes: metadata || {},
      created_at: occurred_at || Time.current,
      expires_at: (occurred_at || Time.current) + retention
    )
  end

  def occurred_at
    created_at
  end

  def expired?(now = Time.current)
    expires_at.present? && expires_at <= now
  end

  def purge_expired!
    destroy! if expired?
  end
end
