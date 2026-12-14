class Api::V1::RegistrationBaseController < Api::V1::BaseController
  around_action :handle_registration_failure
  before_action :require_registration_body, if: -> { request.post? }
  before_action :enforce_registration_limit
  before_action :parse_registration_body, if: -> { request.post? }

  private

  attr_reader :attributes

  def enforce_registration_limit
    limit = Registration::AbuseLimit.check(request.env)
    if limit == :unavailable
      rate_limit_unavailable
    elsif limit
      response.set_header("Retry-After", limit.to_s)
      render_error(:too_many_requests, "rate_limited", "Try again later.")
    end
  end

  def require_registration_body
    # Only use the bounded body. Rails params can also contain query and route keys.
    @raw_body = request.delete_header(TaskPilot::RegistrationTransport::BODY)
    invalid_json unless @raw_body
  end

  def parse_registration_body
    text = @raw_body.dup.force_encoding(Encoding::UTF_8)
    return invalid_json unless text.valid_encoding?

    @attributes = JSON.parse(text, max_nesting: 16, allow_duplicate_key: false)
    invalid_json unless @attributes.is_a?(Hash)
  rescue JSON::ParserError
    invalid_json
  end

  def invalid_json
    render_error(:bad_request, "invalid_json", "Send a valid JSON object.")
  end

  def render_accepted
    render json: { status: "accepted", message: "If eligible, check your email for next steps." }, status: :accepted
  end

  def rate_limit_unavailable
    render_error(:service_unavailable, "rate_limit_unavailable", "Registration is temporarily unavailable.")
  end

  def policies_unavailable
    render_error(:service_unavailable, "policies_unavailable", "Registration is temporarily unavailable.")
  end

  def delivery_unavailable
    render_error(:service_unavailable, "delivery_unavailable", "Registration is temporarily unavailable.")
  end

  # Rails publishes the original exception message before invoking rescue_from.
  # Catch failures inside the callback chain, including the request guards.
  def handle_registration_failure
    yield
  rescue StandardError => exception
    Rails.logger.error("Registration API failed (#{exception.class.name})")
    render_error(:internal_server_error, "internal_error", "Registration could not be processed.")
  end
end
