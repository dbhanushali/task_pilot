class AuditEventRetentionJob < ApplicationJob
  queue_as :default

  def perform(now = Time.current)
    AuditEvent.expired(now).delete_all
  end
end

AuditLogRetentionJob = AuditEventRetentionJob
SecurityEventRetentionJob = AuditEventRetentionJob
