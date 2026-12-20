class Api::V1::AdminController < Api::V1::AuthenticatedBaseController
  before_action :require_admin

  def index
    render json: { status: "ok", admin: true }, status: :ok
  end

  private

  def require_admin
    raise ApplicationController::NotAuthorizedError unless current_user.admin?
  end
end
