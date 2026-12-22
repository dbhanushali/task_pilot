class AccountsController < ApplicationController
  before_action :require_authentication

  def show
    @user = current_user
  end

  def deactivate
    return unless require_admin!
    unless recently_authenticated?
      redirect_to account_path, status: :see_other, alert: "Reauthentication required."
      return
    end

    current_user.deactivate!
    begin
      SecurityMailer.account_deactivated(current_user).deliver_now
    rescue StandardError => error
      Rails.logger.warn("Security notification failed (#{error.class.name})")
    end
    redirect_to account_path, status: :see_other, notice: "Account deactivated."
  end

  def request_deletion
    current_user.request_deletion!(password: params[:password].to_s, reason: params[:reason])
    redirect_to account_path, status: :see_other, notice: "Account deletion requested."
  rescue ArgumentError => error
    redirect_to account_path, status: :see_other, alert: error.message
  end

  def confirm_deletion
    current_user.confirm_deletion!(password: params[:password].to_s)
    redirect_to account_path, status: :see_other, notice: "Account deletion confirmed."
  rescue ArgumentError => error
    redirect_to account_path, status: :see_other, alert: error.message
  end

  def cancel_deletion
    return unless require_super_admin!
    unless recently_authenticated?
      redirect_to account_path, status: :see_other, alert: "Reauthentication required."
      return
    end

    current_user.cancel_deletion!
    redirect_to account_path, status: :see_other, notice: "Account deletion cancelled."
  rescue ArgumentError => error
    redirect_to account_path, status: :see_other, alert: error.message
  end

  private

  def require_authentication
    redirect_to login_path, status: :see_other unless user_signed_in?
  end

  def require_admin!
    return true if current_user&.admin?

    redirect_to dashboard_path, status: :see_other, alert: "You are not authorized."
    false
  end

  def require_super_admin!
    return true if current_user&.super_admin?

    redirect_to dashboard_path, status: :see_other, alert: "You are not authorized."
    false
  end
end
