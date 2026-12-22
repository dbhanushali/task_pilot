class AdminController < ApplicationController
  before_action :require_authentication
  before_action :require_admin

  def index
  end

  private

  def require_authentication
    redirect_to login_path, status: :see_other unless user_signed_in?
  end

  def require_admin
    raise ApplicationController::NotAuthorizedError unless current_user.try(:admin?)
  end
end
