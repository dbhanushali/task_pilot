class Users::PasswordsController < Devise::PasswordsController
  prepend_before_action :private_response
  skip_before_action :require_no_authentication, only: %i[change update_password]
  before_action :require_authentication, only: %i[change update_password]

  def create
    super do |resource|
      if resource.try(:persisted?)
        AuditEvent.record!(
          action: "password_reset_requested",
          category: "account",
          result: "success",
          target_user: resource,
          ip_address: request.remote_ip,
          user_agent: request.user_agent,
          request_id: request.request_id
        ) rescue nil
      end
    end
  end

  def update
    super do |resource|
      if resource.try(:persisted?)
        AuditEvent.record!(
          action: "password_reset_completed",
          category: "account",
          result: "success",
          actor: resource,
          target_user: resource,
          ip_address: request.remote_ip,
          user_agent: request.user_agent,
          request_id: request.request_id
        ) rescue nil
      end
    end
  end

  def change
    @user = current_user
  end

  def update_password
    current_password = params.dig(:user, :current_password)
    new_password = params.dig(:user, :password)
    confirmation = params.dig(:user, :password_confirmation)

    unless current_user.valid_password?(current_password)
      flash.now[:alert] = "Current password is incorrect."
      render :change, status: :unprocessable_content and return
    end

    if TaskPilot::CompromisedPassword.compromised?(new_password)
      flash.now[:alert] = "This password is too common or compromised."
      render :change, status: :unprocessable_content and return
    end

    if new_password != confirmation
      flash.now[:alert] = "Password confirmation does not match."
      render :change, status: :unprocessable_content and return
    end

    if current_user.update(password: new_password, password_confirmation: confirmation)
      AuditEvent.record!(action: "password_changed", category: "account", result: "success", actor: (current_user rescue nil), target_user: (current_user rescue nil), ip_address: request.remote_ip, user_agent: request.user_agent, request_id: request.request_id) rescue nil
      revoked_count = current_user.sessions.where("id IS DISTINCT FROM ?", session[:current_session_id]).count
      rotate_sessions_after_privilege_change
      begin
        SecurityMailer.password_changed(current_user).deliver_now
        SecurityMailer.sessions_revoked(current_user, count: revoked_count).deliver_now
      rescue StandardError => error
        Rails.logger.warn("Security notification failed (#{error.class.name})")
      end
      redirect_to dashboard_path, notice: "Your password was changed."
    else
      flash.now[:alert] = current_user.errors.full_messages.to_sentence
      render :change, status: :unprocessable_content
    end
  end

  protected

  def after_sending_reset_password_instructions_path_for(_resource_name)
    login_path
  end

  def after_resetting_password_path_for(_resource)
    dashboard_path
  end

  private

  def rotate_sessions_after_privilege_change
    current_user.forget_me!
    current_session_id = session[:current_session_id]
    current_user.sessions.where("id IS DISTINCT FROM ?", current_session_id).find_each(&:revoke!)
    current_user.sessions.find_by(id: current_session_id)&.revoke!
    new_record, raw_token = Session.create_for(current_user, request)
    session[:current_session_id] = new_record.id
    session[:current_session_token] = raw_token
  end

  def require_authentication
    redirect_to login_path, status: :see_other unless user_signed_in?
  end

  def private_response
    response.set_header("Cache-Control", "no-store")
    response.set_header("Referrer-Policy", "no-referrer")
    response.set_header("X-Robots-Tag", "noindex, nofollow")
  end
end
