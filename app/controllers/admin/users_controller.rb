module Admin
  class UsersController < ApplicationController
    before_action :require_admin

    def index
      if current_user.super_admin?
        @users = User.includes(:roles).order(:id)
      else
        @users = User.includes(:roles).joins(:memberships).where(memberships: { organization_id: current_user.organization_ids }).distinct.order(:id)
      end
    end

    def deactivate
      user = User.friendly.find(params.values_at(:friendly_id, :id).compact.first)
      return unless authorize_user!(user)

      user.deactivate!
      AuditEvent.record!(action: "user_deactivated", category: "account", result: "success", actor: (current_user rescue nil), target_user: user, ip_address: request.remote_ip, user_agent: request.user_agent, request_id: request.request_id) rescue nil
      begin
        SecurityMailer.account_deactivated(user).deliver_now
      rescue StandardError => error
        Rails.logger.warn("Security notification failed (#{error.class.name})")
      end
      redirect_to admin_users_path, status: :see_other, notice: "User deactivated."
    rescue ActiveRecord::RecordNotFound
      redirect_to admin_users_path, status: :see_other, alert: "User not found."
    end

    def reactivate
      user = User.friendly.find(params.values_at(:friendly_id, :id).compact.first)
      return unless authorize_user!(user)

      user.reactivate!
      AuditEvent.record!(action: "user_reactivated", category: "account", result: "success", actor: (current_user rescue nil), target_user: user, ip_address: request.remote_ip, user_agent: request.user_agent, request_id: request.request_id) rescue nil
      redirect_to admin_users_path, status: :see_other, notice: "User reactivated."
    rescue ActiveRecord::RecordNotFound
      redirect_to admin_users_path, status: :see_other, alert: "User not found."
    rescue ArgumentError => error
      redirect_to admin_users_path, status: :see_other, alert: error.message
    end

    def cancel_deletion
      return unless require_super_admin!

      user = User.friendly.find(params.values_at(:friendly_id, :id).compact.first)
      user.cancel_deletion!
      AuditEvent.record!(action: "account_deletion_cancelled", category: "account", result: "success", actor: (current_user rescue nil), target_user: user, ip_address: request.remote_ip, user_agent: request.user_agent, request_id: request.request_id) rescue nil
      redirect_to admin_users_path, status: :see_other, notice: "Account deletion cancelled."
    rescue ActiveRecord::RecordNotFound
      redirect_to admin_users_path, status: :see_other, alert: "User not found."
    rescue ArgumentError => error
      redirect_to admin_users_path, status: :see_other, alert: error.message
    end

    def suspend
      return unless require_super_admin!

      user = User.friendly.find(params.values_at(:friendly_id, :id).compact.first)
      user.suspend!(by: current_user, reason: params[:reason])
      AuditEvent.record!(action: "user_suspended", category: "account", result: "success", actor: (current_user rescue nil), target_user: user, ip_address: request.remote_ip, user_agent: request.user_agent, request_id: request.request_id, metadata: { reason: params[:reason] }) rescue nil
      begin
        SecurityMailer.account_suspended(user).deliver_now
      rescue StandardError => error
        Rails.logger.warn("Security notification failed (#{error.class.name})")
      end
      redirect_to admin_users_path, status: :see_other, notice: "User suspended."
    rescue ActiveRecord::RecordNotFound
      redirect_to admin_users_path, status: :see_other, alert: "User not found."
    end

    def restore
      return unless require_super_admin!

      user = User.friendly.find(params.values_at(:friendly_id, :id).compact.first)
      user.restore!
      AuditEvent.record!(action: "user_restored", category: "account", result: "success", actor: (current_user rescue nil), target_user: user, ip_address: request.remote_ip, user_agent: request.user_agent, request_id: request.request_id) rescue nil
      redirect_to admin_users_path, status: :see_other, notice: "User restored."
    rescue ActiveRecord::RecordNotFound
      redirect_to admin_users_path, status: :see_other, alert: "User not found."
    rescue ArgumentError => error
      redirect_to admin_users_path, status: :see_other, alert: error.message
    end

    def purge
      return unless require_super_admin!

      user = User.friendly.find(params.values_at(:friendly_id, :id).compact.first)
      AuditEvent.record!(action: "user_purged", category: "account", result: "success", actor: (current_user rescue nil), target_user: user, ip_address: request.remote_ip, user_agent: request.user_agent, request_id: request.request_id) rescue nil
      user.purge_account!
      redirect_to admin_users_path, status: :see_other, notice: "User purged."
    rescue ActiveRecord::RecordNotFound
      redirect_to admin_users_path, status: :see_other, alert: "User not found."
    rescue ArgumentError => error
      redirect_to admin_users_path, status: :see_other, alert: error.message
    end

    private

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

    def authorize_user!(user)
      return true if current_user.super_admin?
      return true if current_user.admin? && (current_user.organization_ids.empty? || user.organization_ids.empty? || (current_user.organization_ids & user.organization_ids).any?)

      redirect_to(admin_users_path, status: :see_other, alert: "You are not authorized.")
      false
    end
  end
end
