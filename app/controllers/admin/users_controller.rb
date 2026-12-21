module Admin
  class UsersController < ApplicationController
    before_action :require_admin

    def index
      @users = User.order(:id)
    end

    def suspend
      user = User.find(params[:id])
      user.suspend!(by: current_user, reason: params[:reason])
      redirect_to admin_users_path, status: :see_other, notice: "User suspended."
    rescue ActiveRecord::RecordNotFound
      redirect_to admin_users_path, status: :see_other, alert: "User not found."
    rescue ArgumentError => error
      redirect_to admin_users_path, status: :see_other, alert: error.message
    end

    def restore
      user = User.find(params[:id])
      user.restore!
      redirect_to admin_users_path, status: :see_other, notice: "User restored."
    rescue ActiveRecord::RecordNotFound
      redirect_to admin_users_path, status: :see_other, alert: "User not found."
    rescue ArgumentError => error
      redirect_to admin_users_path, status: :see_other, alert: error.message
    end

    def purge
      user = User.find(params[:id])
      user.purge_account!
      redirect_to admin_users_path, status: :see_other, notice: "User purged."
    rescue ActiveRecord::RecordNotFound
      redirect_to admin_users_path, status: :see_other, alert: "User not found."
    rescue ArgumentError => error
      redirect_to admin_users_path, status: :see_other, alert: error.message
    end

    private

    def require_admin
      redirect_to(user_signed_in? ? dashboard_path : login_path, status: :see_other, alert: "You are not authorized.") unless current_user&.admin?
    end
  end
end
