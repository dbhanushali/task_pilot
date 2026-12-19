class SessionsController < ApplicationController
  prepend_before_action :private_response

  rescue_from ActionController::InvalidAuthenticityToken, with: :invalid_authenticity_token

  def new
    redirect_to dashboard_path, status: :see_other if user_signed_in?
  end

  def destroy
    sign_out(:user)
    reset_session
    redirect_to login_path, status: :see_other
  end

  private

  def invalid_authenticity_token
    head :unprocessable_content
  end

  def private_response
    response.set_header("Cache-Control", "no-store")
    response.set_header("Referrer-Policy", "no-referrer")
    response.set_header("X-Robots-Tag", "noindex, nofollow")
  end
end
