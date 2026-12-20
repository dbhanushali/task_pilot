class AdminController < ApplicationController
  before_action :require_admin

  def index
  end

  private

  def require_admin
    raise ApplicationController::NotAuthorizedError unless current_user&.admin?
  end
end
