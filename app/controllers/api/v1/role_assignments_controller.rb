class Api::V1::RoleAssignmentsController < Api::V1::AuthenticatedBaseController
  ALLOWED_SCOPE_TYPES = %w[Organization].freeze

  before_action :set_assignment, only: %i[destroy]

  def create
    unless current_user.has_permission?("role_assignments:create") || current_user.admin?
      raise ApplicationController::NotAuthorizedError
    end

    user = User.friendly.find(assignment_params[:user_id])
    role = Role.find(assignment_params[:role_id])
    scope = resolve_scope(assignment_params)
    assignment = UserRole.create!(user: user, role: role, scope: scope)
    AuditEvent.record!(
      action: "role_assigned",
      category: "authorization",
      result: "success",
      actor: (current_user rescue nil),
      target_user: user,
      ip_address: request.remote_ip,
      user_agent: request.user_agent,
      request_id: request.request_id,
      metadata: { role: role.name, scope_type: scope&.class&.name, scope_id: scope&.id }
    ) rescue nil
    render json: { role_assignment: { id: assignment.id, user_id: user.id, role_id: role.id } }, status: :created
  rescue ActiveRecord::RecordInvalid, ActiveRecord::RecordNotFound => error
    render_error(:unprocessable_content, "invalid_input", "Role assignment could not be created.")
  end

  def destroy
    unless current_user.has_permission?("role_assignments:destroy") || current_user.admin?
      raise ApplicationController::NotAuthorizedError
    end
    @assignment.destroy!
    AuditEvent.record!(
      action: "role_revoked",
      category: "authorization",
      result: "success",
      actor: (current_user rescue nil),
      target_user: @assignment.user,
      ip_address: request.remote_ip,
      user_agent: request.user_agent,
      request_id: request.request_id,
      metadata: { role: @assignment.role.name }
    ) rescue nil
    render json: { status: "deleted" }, status: :ok
  end

  private

  def set_assignment
    @assignment = UserRole.find(params[:id])
  rescue ActiveRecord::RecordNotFound
    render_error(:not_found, "not_found", "Role assignment not found.") and return
  end

  def assignment_params
    source = params.key?(:role_assignment) ? params[:role_assignment] : params
    source.permit(:user_id, :role_id, :scope_type, :scope_id)
  end

  def resolve_scope(params)
    type = params[:scope_type]
    id = params[:scope_id]
    return nil if type.blank? || id.blank?
    return nil unless ALLOWED_SCOPE_TYPES.include?(type)

    type.constantize.find_by(id: id)
  end
end
