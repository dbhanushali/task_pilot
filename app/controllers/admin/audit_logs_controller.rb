module Admin
  class AuditLogsController < ApplicationController
    before_action :require_authentication
    before_action :require_admin

    def index
      @audit_events = scoped_events.includes(:actor, :target_user).recent.limit(200)
      @expired_count = AuditEvent.expired.count
    end

    def purge_expired
      return unless require_super_admin!

      deleted = AuditEvent.expired.delete_all
      AuditEvent.record!(
        action: "audit_log_retention_purge",
        category: "admin",
        result: "success",
        actor: (current_user rescue nil),
        target_user: nil,
        metadata: { deleted_count: deleted }
      ) rescue nil
      redirect_to admin_audit_logs_path, status: :see_other, notice: "Expired audit records purged."
    end

    private

    def require_authentication
      redirect_to login_path, status: :see_other unless user_signed_in?
    end

    def require_admin
      return true if current_user&.admin?

      redirect_to dashboard_path, status: :see_other, alert: "You are not authorized."
      false
    end

    def require_super_admin!
      return true if current_user&.super_admin?

      redirect_to dashboard_path, status: :see_other, alert: "You are not authorized."
      false
    end

    def scoped_events
      return AuditEvent.all if current_user.organization_ids.empty?

      allowed_user_ids = User.joins(:memberships)
        .where(memberships: { organization_id: current_user.organization_ids })
        .distinct.pluck(:id)

      AuditEvent.where(target_user_id: [ nil ] + allowed_user_ids)
    end
  end
end

Admin::SecurityEventsController = Admin::AuditLogsController
Admin::AuditLogController = Admin::AuditLogsController
