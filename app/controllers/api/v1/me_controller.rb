class Api::V1::MeController < Api::V1::AuthenticatedBaseController
  def show
    user = current_user
    render json: {
      user: {
        id: user.id,
        name: user.name,
        email: user.email,
        admin: user.admin?,
        super_admin: user.super_admin?,
        roles: user.roles.map(&:name),
        permissions: Permission.joins(:roles).where(roles: { id: user.roles.select(:id) }).distinct.pluck(:name)
      }
    }, status: :ok
  end
end
