class Users::SessionsController < ApplicationController
  prepend_before_action :private_response
  before_action :require_authentication

  def index
    @sessions = current_user.sessions.order(last_activity_at: :desc)
    @current_session_id = session[:current_session_id]
  end

  def destroy
    session_record = current_user.sessions.find(params[:id])
    was_current = session_record.id == session[:current_session_id]
    session_record.revoke!

    if was_current
      sign_out(:user)
      reset_session
      redirect_to login_path, status: :see_other
    else
      redirect_to account_sessions_path, notice: "Session revoked."
    end
  rescue ActiveRecord::RecordNotFound
    redirect_to account_sessions_path, alert: "Session not found."
  end

  def destroy_all
    current_user.forget_me!
    current_user.sessions.find_each(&:revoke!)
    sign_out(:user)
    reset_session
    redirect_to login_path, status: :see_other, notice: "All sessions revoked."
  end

  private

  def require_authentication
    redirect_to login_path, status: :see_other unless user_signed_in?
  end

  def private_response
    response.set_header("Cache-Control", "no-store")
    response.set_header("Referrer-Policy", "no-referrer")
    response.set_header("X-Robots-Tag", "noindex, nofollow")
  end
end
