class Users::PasswordsController < Devise::PasswordsController
  prepend_before_action :private_response

  protected

  def after_sending_reset_password_instructions_path_for(_resource_name)
    login_path
  end

  def after_resetting_password_path_for(_resource)
    dashboard_path
  end

  private

  def private_response
    response.set_header("Cache-Control", "no-store")
    response.set_header("Referrer-Policy", "no-referrer")
    response.set_header("X-Robots-Tag", "noindex, nofollow")
  end
end
