class AccountsController < ApplicationController
  before_action :require_authentication

  def show
    @user = current_user
  end

  def deactivate
    current_user.deactivate!
    redirect_to account_path, status: :see_other, notice: "Account deactivated."
  rescue ArgumentError => error
    redirect_to account_path, status: :see_other, alert: error.message
  end

  def reactivate
    current_user.reactivate!
    redirect_to account_path, status: :see_other, notice: "Account reactivated."
  rescue ArgumentError => error
    redirect_to account_path, status: :see_other, alert: error.message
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
    current_user.cancel_deletion!
    redirect_to account_path, status: :see_other, notice: "Account deletion cancelled."
  rescue ArgumentError => error
    redirect_to account_path, status: :see_other, alert: error.message
  end

  private

  def require_authentication
    redirect_to login_path, status: :see_other unless user_signed_in?
  end
end
