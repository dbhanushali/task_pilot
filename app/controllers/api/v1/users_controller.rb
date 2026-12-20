class Api::V1::UsersController < Api::V1::AuthenticatedBaseController
  before_action :set_user, only: %i[show update]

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
    render json: { user: user_json(@user.reload) }, status: :ok
  rescue ActiveRecord::RecordInvalid => error
    render_error(:unprocessable_content, "invalid_input", "User could not be updated.", fields: error.record.errors.to_hash.transform_keys(&:to_s).transform_values { |messages| messages.first.to_s })
  end

  private

  def set_user
    @user = User.find(params[:id])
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
      name: user.name,
      email: user.email,
      admin: user.admin?,
      super_admin: user.super_admin?,
      roles: user.roles.map(&:name)
    }
  end
end
