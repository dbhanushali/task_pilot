class Api::V1::UsersController < Api::V1::AuthenticatedBaseController
  before_action :set_user, only: %i[show update suspend restore purge deactivate reactivate cancel_deletion]

  def index
    authorize User.new, :index?
    users = policy_scope(User)
    render json: { users: users.map { |user| user_json(user) } }, status: :ok
  end

  def show
    authorize @user, :show?
    render json: { user: user_json(@user) }, status: :ok
  end

  def update
    authorize @user, :update?
    @user.update!(user_update_params)
    assign_roles if role_assignment_requested?
    AuditEvent.record!(action: "user_updated", category: "account", result: "success", actor: current_user, target_user: @user, ip_address: request.remote_ip, user_agent: request.user_agent, request_id: request.request_id) rescue nil
    render json: { user: user_json(@user.reload) }, status: :ok
  rescue ActiveRecord::RecordInvalid => error
    render_error(:unprocessable_content, "invalid_input", "User could not be updated.", fields: error.record.errors.to_hash.transform_keys(&:to_s).transform_values { |messages| messages.first.to_s })
  end

  def suspend
    require_super_admin!
    @user.suspend!(by: current_user, reason: source_params[:reason])
    AuditEvent.record!(action: "user_suspended", category: "account", result: "success", actor: current_user, target_user: @user, ip_address: request.remote_ip, user_agent: request.user_agent, request_id: request.request_id, metadata: { reason: source_params[:reason] }) rescue nil
    render json: { user: user_json(@user.reload) }, status: :ok
  end

  def restore
    require_super_admin!
    @user.restore!
    AuditEvent.record!(action: "user_restored", category: "account", result: "success", actor: current_user, target_user: @user, ip_address: request.remote_ip, user_agent: request.user_agent, request_id: request.request_id) rescue nil
    render json: { user: user_json(@user.reload) }, status: :ok
  rescue ArgumentError => error
    render_error(:unprocessable_content, "invalid_input", error.message)
  end

  def purge
    require_super_admin!
    AuditEvent.record!(action: "user_purged", category: "account", result: "success", actor: current_user, target_user: @user, ip_address: request.remote_ip, user_agent: request.user_agent, request_id: request.request_id) rescue nil
    @user.purge_account!
    render json: { status: "deleted" }, status: :ok
  rescue ArgumentError => error
    render_error(:unprocessable_content, "invalid_input", error.message)
  end

  def deactivate
    require_admin!
    authorize_deactivation!(@user)
    @user.deactivate!
    AuditEvent.record!(action: "user_deactivated", category: "account", result: "success", actor: current_user, target_user: @user, ip_address: request.remote_ip, user_agent: request.user_agent, request_id: request.request_id) rescue nil
    render json: { user: user_json(@user.reload) }, status: :ok
  end

  def reactivate
    require_admin!
    authorize_deactivation!(@user)
    @user.reactivate!
    AuditEvent.record!(action: "user_reactivated", category: "account", result: "success", actor: current_user, target_user: @user, ip_address: request.remote_ip, user_agent: request.user_agent, request_id: request.request_id) rescue nil
    render json: { user: user_json(@user.reload) }, status: :ok
  rescue ArgumentError => error
    render_error(:unprocessable_content, "invalid_input", error.message)
  end

  def cancel_deletion
    require_super_admin!
    @user.cancel_deletion!
    AuditEvent.record!(action: "account_deletion_cancelled", category: "account", result: "success", actor: current_user, target_user: @user, ip_address: request.remote_ip, user_agent: request.user_agent, request_id: request.request_id) rescue nil
    render json: { user: user_json(@user.reload) }, status: :ok
  rescue ArgumentError => error
    render_error(:unprocessable_content, "invalid_input", error.message)
  end

  private

  def set_user
    @user = User.friendly.find(params.values_at(:friendly_id, :id).compact.first)
  rescue ActiveRecord::RecordNotFound
    render_error(:not_found, "not_found", "User not found.") and return
  end

  def source_params
    params.key?(:user) ? params[:user] : params
  end

  def user_update_params
    source_params.permit(:name).to_h
  end

  def role_assignment_requested?
    source_params.key?(:role_ids) || source_params.key?(:role_names) || source_params.key?(:roles)
  end

  def assign_roles
    unless current_user.has_permission?("role_assignments:create") || current_user.admin?
      raise ApplicationController::NotAuthorizedError
    end

    roles = if source_params[:role_ids].present?
              Role.where(id: source_params[:role_ids])
    elsif source_params[:role_names].present? || source_params[:roles].present?
              names = Array(source_params[:role_names] || source_params[:roles])
              Role.where(name: names)
    else
              @user.roles
    end
    @user.roles = roles
  end

  def user_json(user)
    {
      id: user.id,
      slug: user.slug,
      friendly_id: user.friendly_id,
      name: user.name,
      email: user.email,
      admin: user.admin?,
      super_admin: user.super_admin?,
      roles: user.roles.map(&:name),
      account_status: user.account_status,
      deactivated_at: user.deactivated_at,
      suspended_at: user.suspended_at,
      deletion_requested_at: user.deletion_requested_at,
      deletion_scheduled_at: user.deletion_scheduled_at,
      deletion_confirmed_at: user.deletion_confirmed_at,
      deletion_cancelled_at: user.deletion_cancelled_at
    }
  end

  def require_admin!
    raise ApplicationController::NotAuthorizedError unless current_user.admin?
  end

  def require_super_admin!
    raise ApplicationController::NotAuthorizedError unless current_user.super_admin?
  end

  def authorize_deactivation!(target)
    return if current_user.super_admin?
    return if current_user.admin? && (current_user.organization_ids.empty? || target.organization_ids.empty? || (current_user.organization_ids & target.organization_ids).any?)

    raise ApplicationController::NotAuthorizedError
  end
end
