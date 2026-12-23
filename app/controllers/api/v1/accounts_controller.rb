class Api::V1::AccountsController < Api::V1::AuthenticatedBaseController
  def deactivate
    require_admin!
    unless recently_authenticated?
      render_error(:forbidden, "reauthentication_required", "Reauthentication required.")
      return
    end
    current_user.deactivate!
    AuditEvent.record!(action: "account_deactivated", category: "account", result: "success", actor: current_user, target_user: current_user, ip_address: request.remote_ip, user_agent: request.user_agent, request_id: request.request_id) rescue nil
    begin
      SecurityMailer.account_deactivated(current_user).deliver_now
    rescue StandardError => error
      Rails.logger.warn("Security notification failed (#{error.class.name})")
    end
    render json: { user: account_json(current_user.reload) }, status: :ok
  end

  def request_deletion
    current_user.request_deletion!(
      password: deletion_password,
      reason: deletion_reason
    )
    AuditEvent.record!(action: "account_deletion_requested", category: "account", result: "success", actor: current_user, target_user: current_user, ip_address: request.remote_ip, user_agent: request.user_agent, request_id: request.request_id) rescue nil
    render json: { user: account_json(current_user.reload) }, status: :ok
  rescue ArgumentError => error
    render_error(:unprocessable_content, "invalid_input", error.message)
  end

  def confirm_deletion
    current_user.confirm_deletion!(password: deletion_password)
    AuditEvent.record!(action: "account_deletion_confirmed", category: "account", result: "success", actor: current_user, target_user: current_user, ip_address: request.remote_ip, user_agent: request.user_agent, request_id: request.request_id) rescue nil
    render json: { user: account_json(current_user.reload) }, status: :ok
  rescue ArgumentError => error
    render_error(:unprocessable_content, "invalid_input", error.message)
  end

  def cancel_deletion
    require_super_admin!
    unless recently_authenticated?
      render_error(:forbidden, "reauthentication_required", "Reauthentication required.")
      return
    end
    current_user.cancel_deletion!
    AuditEvent.record!(action: "account_deletion_cancelled", category: "account", result: "success", actor: current_user, target_user: current_user, ip_address: request.remote_ip, user_agent: request.user_agent, request_id: request.request_id) rescue nil
    render json: { user: account_json(current_user.reload) }, status: :ok
  rescue ArgumentError => error
    render_error(:unprocessable_content, "invalid_input", error.message)
  end

  private

  def require_admin!
    raise ApplicationController::NotAuthorizedError unless current_user.admin?
  end

  def require_super_admin!
    raise ApplicationController::NotAuthorizedError unless current_user.super_admin?
  end

  def deletion_password
    source_params[:password].to_s
  end

  def deletion_reason
    source_params[:reason]
  end

  def source_params
    params.key?(:account) ? params[:account] : params
  end

  def account_json(user)
    {
      id: user.id,
      name: user.name,
      email: user.email,
      account_status: user.account_status,
      deactivated_at: user.deactivated_at,
      suspended_at: user.suspended_at,
      deletion_requested_at: user.deletion_requested_at,
      deletion_scheduled_at: user.deletion_scheduled_at,
      deletion_confirmed_at: user.deletion_confirmed_at,
      deletion_cancelled_at: user.deletion_cancelled_at
    }
  end
end
