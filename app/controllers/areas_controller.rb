class AreasController < ApplicationController
  before_action :require_authentication
  before_action :set_area, only: %i[show edit update destroy archive unarchive restore restore_archived soft_delete restore_deleted recover purge permanent permanently_delete duplicate merge]

  def new
    @area = Area.new(area_params_for_new)
    @area.organization_id = current_organization&.id if @area.organization_id.blank?
    @organizations = organizations_for_form
  end

  def create
    @area = Area.new(area_params)
    authorize @area, :create?
    @area.save!
    AuditEvent.record!(action: "area_created", category: "planning", result: "success", actor: current_user, ip_address: request.remote_ip, user_agent: request.user_agent, request_id: request.request_id, metadata: { area: @area.name, organization_id: @area.organization_id, weight: @area.weight.to_s }) rescue nil
    redirect_to area_path(@area), status: :see_other, notice: "Area created."
  rescue ActiveRecord::RecordInvalid => error
    flash.now[:alert] = "Area could not be created."
    render :new, status: :unprocessable_content
  end

  def index
    @status = params[:status].to_s
    base_scope = @status == "deleted" ? Area.with_deleted.deleted : Area
    @areas = policy_scope(base_scope)
    @areas = @areas.archived if @status == "archived"
    @areas = @areas.active if @status.blank? || @status == "active"
  end

  def show
    authorize @area, :show?
  end

  def edit
    authorize @area, :update?
    @area.organization_id = current_organization&.id if @area.organization_id.blank?
    @organizations = organizations_for_form
  end

  def update
    authorize @area, :update?
    @area.update!(area_params)
    AuditEvent.record!(action: "area_updated", category: "planning", result: "success", actor: current_user, ip_address: request.remote_ip, user_agent: request.user_agent, request_id: request.request_id, metadata: { area_id: @area.id }) rescue nil
    redirect_to area_path(@area), status: :see_other, notice: "Area updated."
  rescue ActiveRecord::RecordInvalid => error
    flash.now[:alert] = "Area could not be updated."
    render :edit, status: :unprocessable_content
  end

  def destroy
    authorize @area, :destroy?
    @area.soft_delete!
    AuditEvent.record!(action: "area_deleted", category: "planning", result: "success", actor: current_user, ip_address: request.remote_ip, user_agent: request.user_agent, request_id: request.request_id, metadata: { area_id: @area.id }) rescue nil
    redirect_to areas_path, status: :see_other, notice: "Area deleted."
  rescue ArgumentError => error
    redirect_to area_path(@area), status: :see_other, alert: error.message
  end

  def archive
    authorize @area, :archive?
    @area.archive!
    AuditEvent.record!(action: "area_archived", category: "planning", result: "success", actor: current_user, ip_address: request.remote_ip, user_agent: request.user_agent, request_id: request.request_id, metadata: { area_id: @area.id }) rescue nil
    redirect_to area_path(@area), status: :see_other, notice: "Area archived."
  end

  def unarchive
    authorize @area, :unarchive?
    @area.unarchive!
    AuditEvent.record!(action: "area_unarchived", category: "planning", result: "success", actor: current_user, ip_address: request.remote_ip, user_agent: request.user_agent, request_id: request.request_id, metadata: { area_id: @area.id }) rescue nil
    redirect_to area_path(@area), status: :see_other, notice: "Area unarchived."
  end

  def restore
    if @area.archived?
      authorize @area, :restore_archived?
      @area.restore_archived!
      AuditEvent.record!(action: "area_restored_archived", category: "planning", result: "success", actor: current_user, ip_address: request.remote_ip, user_agent: request.user_agent, request_id: request.request_id, metadata: { area_id: @area.id }) rescue nil
    elsif @area.deleted?
      authorize @area, :restore_deleted?
      @area.restore_deleted!
      AuditEvent.record!(action: "area_restored_deleted", category: "planning", result: "success", actor: current_user, ip_address: request.remote_ip, user_agent: request.user_agent, request_id: request.request_id, metadata: { area_id: @area.id }) rescue nil
    else
      redirect_to area_path(@area), status: :see_other, alert: "Area does not need restoration."
      return
    end
    redirect_to area_path(@area), status: :see_other, notice: "Area restored."
  rescue ArgumentError => error
    redirect_to area_path(@area), status: :see_other, alert: error.message
  end

  def restore_archived
    authorize @area, :restore_archived?
    @area.restore_archived!
    AuditEvent.record!(action: "area_restored_archived", category: "planning", result: "success", actor: current_user, ip_address: request.remote_ip, user_agent: request.user_agent, request_id: request.request_id, metadata: { area_id: @area.id }) rescue nil
    redirect_to area_path(@area), status: :see_other, notice: "Area restored."
  rescue ArgumentError => error
    redirect_to area_path(@area), status: :see_other, alert: error.message
  end

  def soft_delete
    authorize @area, :soft_delete?
    @area.soft_delete!
    AuditEvent.record!(action: "area_soft_deleted", category: "planning", result: "success", actor: current_user, ip_address: request.remote_ip, user_agent: request.user_agent, request_id: request.request_id, metadata: { area_id: @area.id }) rescue nil
    redirect_to areas_path, status: :see_other, notice: "Area moved to trash."
  end

  def restore_deleted
    authorize @area, :restore_deleted?
    @area.restore_deleted!
    AuditEvent.record!(action: "area_restored_deleted", category: "planning", result: "success", actor: current_user, ip_address: request.remote_ip, user_agent: request.user_agent, request_id: request.request_id, metadata: { area_id: @area.id }) rescue nil
    redirect_to area_path(@area), status: :see_other, notice: "Area restored."
  rescue ArgumentError => error
    redirect_to areas_path(status: "deleted"), status: :see_other, alert: error.message
  end

  def recover
    restore_deleted
  end

  def purge
    authorize @area, :purge?
    AuditEvent.record!(action: "area_purged", category: "planning", result: "success", actor: current_user, ip_address: request.remote_ip, user_agent: request.user_agent, request_id: request.request_id, metadata: { area_id: @area.id }) rescue nil
    @area.purge!
    redirect_to areas_path(status: "deleted"), status: :see_other, notice: "Area permanently deleted."
  rescue ArgumentError => error
    redirect_to areas_path(status: "deleted"), status: :see_other, alert: error.message
  end

  def permanent
    purge
  end

  def permanently_delete
    purge
  end

  def duplicate
    authorize @area, :duplicate?
    new_area = @area.duplicate(include: Array(params[:include]))
    AuditEvent.record!(action: "area_duplicated", category: "planning", result: "success", actor: current_user, ip_address: request.remote_ip, user_agent: request.user_agent, request_id: request.request_id, metadata: { source_area_id: @area.id, area_id: new_area.id }) rescue nil
    redirect_to area_path(new_area), status: :see_other, notice: "Area duplicated."
  end

  def merge
    target = @area || find_merge_target
    return unless target

    authorize target, :update?
    sources = Area.with_deleted.where(id: merge_source_ids)
    sources.each { |source| authorize source, :update? }

    unless sources.all? { |source| source.organization_id == target.organization_id }
      redirect_to target_area_path(target), status: :see_other, alert: "Areas must belong to the same organization."
      return
    end

    Area.merge!(target: target, sources: sources.where.not(id: target.id))
    AuditEvent.record!(action: "areas_merged", category: "planning", result: "success", actor: current_user, ip_address: request.remote_ip, user_agent: request.user_agent, request_id: request.request_id, metadata: { target_area_id: target.id, source_area_ids: merge_source_ids }) rescue nil
    redirect_to area_path(target), status: :see_other, notice: "Areas merged."
  rescue ActiveRecord::RecordNotFound
    redirect_to areas_path, status: :see_other, alert: "Area not found."
  rescue ActiveRecord::RecordInvalid, ArgumentError => error
    redirect_to areas_path, status: :see_other, alert: error.message
  end

  private

  def require_authentication
    redirect_to login_path, status: :see_other unless user_signed_in?
  end

  def set_area
    return unless params[:id].present?

    @area = Area.with_deleted.find(params[:id])
    authorize @area, :show?
  rescue ActiveRecord::RecordNotFound
    redirect_to areas_path, status: :see_other, alert: "Area not found."
    nil
  end

  def find_merge_target
    Area.with_deleted.find(params[:target_id] || params.dig(:area, :target_id))
  end

  def area_params
    params.require(:area).permit(:name, :description, :weight, :organization_id)
  rescue ActionController::ParameterMissing
    params.permit(:name, :description, :weight, :organization_id)
  end

  def area_params_for_new
    return {} unless params[:area].present?

    params.require(:area).permit(:name, :description, :weight, :organization_id)
  end

  def organizations_for_form
    if current_user&.admin? || current_user&.super_admin?
      Organization.all
    else
      Organization.where(id: Array(current_user&.organization_ids))
    end
  end

  def merge_source_ids
    ids = params[:source_ids] || params[:source_id] || params.dig(:area, :source_ids) || params.dig(:area, :source_id)
    Array(ids).map(&:to_i)
  end

  def target_area_path(area)
    area_path(area)
  end
end
