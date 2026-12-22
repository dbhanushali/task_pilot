class Api::V1::RolesController < Api::V1::AuthenticatedBaseController
  before_action :set_role, only: %i[show update destroy]

  def index
    authorize Role.new, :index?
    roles = policy_scope(Role)
    render json: { roles: roles.map { |role| role_json(role) } }, status: :ok
  end

  def show
    render json: { role: role_json(@role) }, status: :ok
  end

  def create
    authorize Role.new, :create?
    role = Role.create!(role_create_params)
    sync_permissions(role, requested_permission_names)
    AuditEvent.record!(
      action: "role_created",
      category: "authorization",
      result: "success",
      actor: (current_user rescue nil),
      ip_address: request.remote_ip,
      user_agent: request.user_agent,
      request_id: request.request_id,
      metadata: { role: role.name, permissions: requested_permission_names }
    ) rescue nil
    render json: { role: role_json(role.reload) }, status: :created
  rescue ActiveRecord::RecordInvalid => error
    render_error(:unprocessable_content, "invalid_input", "Role could not be created.", fields: error.record.errors.to_hash.transform_keys(&:to_s).transform_values { |messages| messages.first.to_s })
  end

  def update
    authorize @role, :update?
    @role.update!(role_update_params)
    sync_permissions(@role, requested_permission_names) if permission_names_requested?
    AuditEvent.record!(
      action: "role_updated",
      category: "authorization",
      result: "success",
      actor: (current_user rescue nil),
      ip_address: request.remote_ip,
      user_agent: request.user_agent,
      request_id: request.request_id,
      metadata: { role: @role.name, permissions_changed: permission_names_requested? }
    ) rescue nil
    render json: { role: role_json(@role.reload) }, status: :ok
  rescue ActiveRecord::RecordInvalid => error
    render_error(:unprocessable_content, "invalid_input", "Role could not be updated.", fields: error.record.errors.to_hash.transform_keys(&:to_s).transform_values { |messages| messages.first.to_s })
  end

  def destroy
    authorize @role, :destroy?
    role_name = @role.name
    @role.destroy!
    AuditEvent.record!(
      action: "role_destroyed",
      category: "authorization",
      result: "success",
      actor: (current_user rescue nil),
      ip_address: request.remote_ip,
      user_agent: request.user_agent,
      request_id: request.request_id,
      metadata: { role: role_name }
    ) rescue nil
    render json: { status: "deleted" }, status: :ok
  rescue ActiveRecord::RecordNotDestroyed
    render_error(:unprocessable_content, "invalid_input", "Role could not be deleted.")
  end

  private

  def set_role
    @role = Role.find(params[:id])
    authorize @role
  rescue ActiveRecord::RecordNotFound
    render_error(:not_found, "not_found", "Role not found.") and return
  end

  def source_params
    params.key?(:role) ? params[:role] : params
  end

  def role_create_params
    source_params.permit(:name, :description).to_h
  end

  def role_update_params
    source_params.permit(:name, :description).to_h
  end

  def requested_permission_names
    value = source_params[:permissions] || source_params[:permission_names]
    Array(value).map(&:to_s)
  end

  def permission_names_requested?
    source_params.key?(:permissions) || source_params.key?(:permission_names)
  end

  def sync_permissions(role, names)
    desired = Permission.where(name: names)
    role.permissions = desired
  end

  def role_json(role)
    {
      id: role.id,
      name: role.name,
      description: role.description,
      system: role.system,
      permissions: role.permissions.pluck(:name)
    }
  end
end
