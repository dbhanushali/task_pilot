class DashboardController < ApplicationController
  prepend_before_action :private_response
  before_action :require_authentication

  def index
  end

  private

  def require_authentication
    return if current_user

    redirect_to login_path(redirect_to: request.fullpath), status: :see_other
  end

  def private_response
    response.set_header("Cache-Control", "no-store")
    response.set_header("Referrer-Policy", "no-referrer")
    response.set_header("X-Robots-Tag", "noindex, nofollow")
  end
end
