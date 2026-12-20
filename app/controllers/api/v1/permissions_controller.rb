class Api::V1::PermissionsController < Api::V1::AuthenticatedBaseController
  def index
    unless current_user.has_permission?("permissions:manage") || current_user.has_permission?("roles:read") || current_user.admin?
      raise ApplicationController::NotAuthorizedError
    end
    permissions = Permission.all
    render json: { permissions: permissions.map { |permission| permission_json(permission) } }, status: :ok
  end

  private

  def permission_json(permission)
    {
      id: permission.id,
      name: permission.name,
      resource: permission.resource,
      action: permission.action,
      description: permission.description
    }
  end
end
