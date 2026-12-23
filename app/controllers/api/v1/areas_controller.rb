class Api::V1::AreasController < Api::V1::AuthenticatedBaseController
  before_action :set_area, only: %i[show update destroy archive unarchive restore restore_archived soft_delete restore_deleted recover purge permanent permanently_delete duplicate copy]

  RETENTION_PERIOD = Area::RETENTION_PERIOD

  def index
    authorize Area.new, :index?
    base = %w[deleted trash all].include?(params[:status].to_s) ? Area.with_deleted : Area
    areas = policy_scope(base)
    areas = filter_by_status(areas, params[:status])
    render json: { areas: areas.map { |area| area_json(area) } }, status: :ok
  end

  def show
    authorize @area, :show?
    render json: { area: area_json(@area) }, status: :ok
  end

  def create
    area = Area.new(area_params)
    authorize area, :create?
    area.save!
    AuditEvent.record!(action: "area_created", category: "planning", result: "success", actor: current_user, ip_address: request.remote_ip, user_agent: request.user_agent, request_id: request.request_id, metadata: { area: area.name, organization_id: area.organization_id, weight: area.weight.to_s }) rescue nil
    render json: { area: area_json(area) }, status: :created
  rescue ActiveRecord::RecordInvalid => error
    render_error(:unprocessable_content, "invalid_input", "Area could not be created.", fields: error.record.errors.to_hash.transform_keys(&:to_s).transform_values { |messages| messages.first.to_s })
  end

  def update
    authorize @area, :update?
    @area.update!(area_params)
    AuditEvent.record!(action: "area_updated", category: "planning", result: "success", actor: current_user, ip_address: request.remote_ip, user_agent: request.user_agent, request_id: request.request_id, metadata: { area_id: @area.id }) rescue nil
    render json: { area: area_json(@area.reload) }, status: :ok
  rescue ActiveRecord::RecordInvalid => error
    render_error(:unprocessable_content, "invalid_input", "Area could not be updated.", fields: error.record.errors.to_hash.transform_keys(&:to_s).transform_values { |messages| messages.first.to_s })
  end

  def destroy
    authorize @area, :destroy?
    @area.soft_delete!
    AuditEvent.record!(action: "area_deleted", category: "planning", result: "success", actor: current_user, ip_address: request.remote_ip, user_agent: request.user_agent, request_id: request.request_id, metadata: { area_id: @area.id }) rescue nil
    render json: { area: area_json(@area.reload) }, status: :ok
  end

  def archive
    authorize @area, :archive?
    @area.archive!
    AuditEvent.record!(action: "area_archived", category: "planning", result: "success", actor: current_user, ip_address: request.remote_ip, user_agent: request.user_agent, request_id: request.request_id, metadata: { area_id: @area.id }) rescue nil
    render json: { area: area_json(@area.reload) }, status: :ok
  end

  def unarchive
    authorize @area, :unarchive?
    @area.unarchive!
    AuditEvent.record!(action: "area_unarchived", category: "planning", result: "success", actor: current_user, ip_address: request.remote_ip, user_agent: request.user_agent, request_id: request.request_id, metadata: { area_id: @area.id }) rescue nil
    render json: { area: area_json(@area.reload) }, status: :ok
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
      render_error(:unprocessable_content, "invalid_input", "Area does not need restoration.") and return
    end
    render json: { area: area_json(@area.reload) }, status: :ok
  rescue ArgumentError => error
    render_error(:unprocessable_content, "invalid_input", error.message)
  end

  def restore_archived
    authorize @area, :restore_archived?
    @area.restore_archived!
    AuditEvent.record!(action: "area_restored_archived", category: "planning", result: "success", actor: current_user, ip_address: request.remote_ip, user_agent: request.user_agent, request_id: request.request_id, metadata: { area_id: @area.id }) rescue nil
    render json: { area: area_json(@area.reload) }, status: :ok
  rescue ArgumentError => error
    render_error(:unprocessable_content, "invalid_input", error.message)
  end

  def soft_delete
    authorize @area, :soft_delete?
    @area.soft_delete!
    AuditEvent.record!(action: "area_soft_deleted", category: "planning", result: "success", actor: current_user, ip_address: request.remote_ip, user_agent: request.user_agent, request_id: request.request_id, metadata: { area_id: @area.id }) rescue nil
    render json: { area: area_json(@area.reload) }, status: :ok
  end

  def restore_deleted
    authorize @area, :restore_deleted?
    @area.restore_deleted!
    AuditEvent.record!(action: "area_restored_deleted", category: "planning", result: "success", actor: current_user, ip_address: request.remote_ip, user_agent: request.user_agent, request_id: request.request_id, metadata: { area_id: @area.id }) rescue nil
    render json: { area: area_json(@area.reload) }, status: :ok
  rescue ArgumentError => error
    render_error(:unprocessable_content, "invalid_input", error.message)
  end

  def recover
    restore_deleted
  end

  def purge
    authorize @area, :purge?
    AuditEvent.record!(action: "area_purged", category: "planning", result: "success", actor: current_user, ip_address: request.remote_ip, user_agent: request.user_agent, request_id: request.request_id, metadata: { area_id: @area.id }) rescue nil
    @area.purge!
    render json: { status: "deleted" }, status: :ok
  end

  def permanent
    purge
  end

  def permanently_delete
    purge
  end

  def duplicate
    authorize @area, :duplicate?
    new_area = @area.duplicate(include: Array(source_params[:include]))
    AuditEvent.record!(action: "area_duplicated", category: "planning", result: "success", actor: current_user, ip_address: request.remote_ip, user_agent: request.user_agent, request_id: request.request_id, metadata: { source_area_id: @area.id, area_id: new_area.id }) rescue nil
    render json: { area: area_json(new_area) }, status: :created
  end

  def copy
    duplicate
  end

  def merge
    target = merge_target
    return if performed?

    sources = Area.with_deleted.where(id: merge_source_ids)
    authorize target, :update?
    sources.each { |source| authorize source, :update? }

    unless sources.all? { |source| source.organization_id == target.organization_id }
      render_error(:unprocessable_content, "invalid_input", "Areas must belong to the same organization.") and return
    end

    Area.merge!(target: target, sources: sources.where.not(id: target.id))
    AuditEvent.record!(action: "areas_merged", category: "planning", result: "success", actor: current_user, ip_address: request.remote_ip, user_agent: request.user_agent, request_id: request.request_id, metadata: { target_area_id: target.id, source_area_ids: merge_source_ids }) rescue nil
    render json: { area: area_json(target.reload) }, status: :ok
  rescue ActiveRecord::RecordInvalid, ArgumentError => error
    render_error(:unprocessable_content, "invalid_input", error.message)
  end

  private

  def set_area
    @area = Area.with_deleted.find(params[:id])
    authorize @area, :show?
  rescue ActiveRecord::RecordNotFound
    render_error(:not_found, "not_found", "Area not found.") and return
  end

  def source_params
    params.key?(:area) ? params[:area] : params
  end

  def area_params
    source_params.permit(:organization_id, :name, :description, :weight, :color, :icon, :archived_at).to_h
  end

  def merge_target
    if params[:id].present?
      Area.with_deleted.find(params[:id])
    else
      Area.with_deleted.find(source_params[:target_id] || params[:target_id])
    end
  rescue ActiveRecord::RecordNotFound
    render_error(:not_found, "not_found", "Area not found.") and return nil
  end

  def merge_source_ids
    ids = source_params[:source_ids] || source_params[:source_id] || params[:source_ids] || params[:source_id]
    Array(ids).map(&:to_i)
  end

  def filter_by_status(areas, status)
    case status.to_s
    when "archived"
      areas.archived
    when "deleted", "trash"
      areas.deleted
    when "all"
      areas
    else
      areas.active
    end
  end

  def area_json(area)
    {
      id: area.id,
      code: area.code,
      area_id: area.code,
      organization_id: area.organization_id,
      name: area.name,
      description: area.description,
      color: area.color,
      icon: area.icon,
      weight: area.weight.to_f,
      status: area_status(area),
      archived_at: area.archived_at,
      deleted_at: area.deleted_at,
      merged_into_id: area.merged_into_id,
      merged: area.merged?,
      restorable: area.restorable_deleted?,
      purgable: area.purgable?,
      retention_period_days: Area::RETENTION_PERIOD.in_days.to_i,
      projects: [],
      progress: nil
    }
  end

  def area_status(area)
    return "deleted" if area.deleted?
    return "archived" if area.archived?

    "active"
  end
end
