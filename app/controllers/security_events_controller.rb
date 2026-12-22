class SecurityEventsController < ApplicationController
  before_action :require_authentication

  def index
    @security_events = AuditEvent.for_user(current_user).recent.limit(100)
    @login_history = current_user.sessions.order(created_at: :desc).limit(100)
    @last_login_at = current_user.last_login_at
  end

  private

  def require_authentication
    redirect_to login_path, status: :see_other unless user_signed_in?
  end
end

AccountSecurityEventsController = SecurityEventsController
