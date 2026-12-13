class Api::V1::BaseController < ActionController::API
  wrap_parameters false

  before_action :set_response_headers

  private

  def set_response_headers
    response.headers.merge!(Api::V1::JsonResponse::HEADERS)
  end

  def render_error(status, code, message, fields: nil)
    render json: Api::V1::JsonResponse.error(code, message, fields: fields), status: status
  end
end
