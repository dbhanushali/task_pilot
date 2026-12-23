class Api::V1::AreasController < Api::V1::AuthenticatedBaseController
  before_action :set_area, only: %i[show]

  def index
    authorize Area.new, :index?
    areas = policy_scope(Area)
    render json: { areas: areas.map { |area| area_json(area) } }, status: :ok
  end

  def show
    render json: { area: area_json(@area) }, status: :ok
  end

  def create
    area = Area.new(area_params)
    authorize area, :create?
    area.save!
    AuditEvent.record!(
      action: "area_created",
      category: "planning",
      result: "success",
      actor: (current_user rescue nil),
      ip_address: request.remote_ip,
      user_agent: request.user_agent,
      request_id: request.request_id,
      metadata: { area: area.name, organization_id: area.organization_id, weight: area.weight.to_s }
    ) rescue nil
    render json: { area: area_json(area) }, status: :created
  rescue ActiveRecord::RecordInvalid => error
    render_error(:unprocessable_content, "invalid_input", "Area could not be created.", fields: error.record.errors.to_hash.transform_keys(&:to_s).transform_values { |messages| messages.first.to_s })
  end

  private

  def set_area
    @area = Area.find(params[:id])
    authorize @area
  rescue ActiveRecord::RecordNotFound
    render_error(:not_found, "not_found", "Area not found.") and return
  end

  def source_params
    params.key?(:area) ? params[:area] : params
  end

  def area_params
    source_params.permit(:organization_id, :name, :description, :weight).to_h
  end

  def area_json(area)
    {
      id: area.id,
      organization_id: area.organization_id,
      name: area.name,
      description: area.description,
      weight: area.weight.to_f
    }
  end
end
