class SessionsController < ApplicationController
  prepend_before_action :private_response

  rescue_from ActionController::InvalidAuthenticityToken, with: :invalid_authenticity_token

  def new
    if user_signed_in?
      redirect_to safe_redirect_path(requested_redirect_path) || dashboard_path, status: :see_other
      return
    end

    @redirect_to = safe_redirect_path(requested_redirect_path)
  end

  def destroy
    user = begin
      current_user if user_signed_in?
    rescue Devise::MissingWarden
      nil
    end
    revoke_current_session
    AuditEvent.record!(
      action: "logout_succeeded",
      category: "authentication",
      result: "success",
      actor: user,
      target_user: user,
      ip_address: request.remote_ip,
      user_agent: request.user_agent,
      request_id: request.request_id
    ) rescue nil
    sign_out(:user)
    reset_session
    redirect_to login_path, status: :see_other
  end

  private

  def revoke_current_session
    record = Session.find_by(id: session[:current_session_id])
    record&.revoke!
  end

  private

  def requested_redirect_path
    params[:redirect_to] || params[:return_to] || params[:next]
  end

  def invalid_authenticity_token
    head :unprocessable_content
  end

  def private_response
    response.set_header("Cache-Control", "no-store")
    response.set_header("Referrer-Policy", "no-referrer")
    response.set_header("X-Robots-Tag", "noindex, nofollow")
  end
end
