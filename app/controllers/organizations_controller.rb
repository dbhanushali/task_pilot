class OrganizationsController < ApplicationController
  before_action :require_authentication

  def index
    @organizations = available_organizations
    @current_organization = current_organization
  end

  def switch
    organization_id = params[:id].presence || params[:organization_id].presence
    current_user.switch_current_organization!(organization_id)
    session[:current_organization_id] = current_user.current_organization&.id
    redirect_to safe_redirect_path(params[:redirect_to]) || dashboard_path, status: :see_other, notice: "Organization updated."
  rescue ArgumentError, ActiveRecord::RecordNotFound
    redirect_to organizations_path, status: :see_other, alert: "You cannot work in that organization."
  end
  alias select switch
  alias update switch

  private

  def require_authentication
    redirect_to login_path, status: :see_other unless user_signed_in?
  end
end
