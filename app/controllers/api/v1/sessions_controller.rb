class Api::V1::SessionsController < Api::V1::BaseController
  include Devise::Controllers::Helpers
  include ActionController::RequestForgeryProtection

  protect_from_forgery with: :exception
  rescue_from ActionController::InvalidAuthenticityToken, with: :invalid_authenticity_token

  around_action :handle_failure
  before_action :require_session_body
  before_action :parse_session_body

  def create
    limit = Authentication::RateLimit.check(request.env, @attributes["email"])
    return render_rate_limit_unavailable if limit == :unavailable
    if limit
      response.set_header("Retry-After", limit.to_s)
      return render_error(:too_many_requests, "rate_limited", "Too many attempts. Try again later.")
    end

    result = Authentication::SignIn.call(@attributes)
    case result.status
    when :authenticated
      reset_session
      result.user.remember_me = Authentication::Input.new(@attributes).remember_me
      session_record, raw_token = Session.create_for(result.user, request)
      sign_in(:user, result.user)
      session[:current_session_id] = session_record.id
      session[:current_session_token] = raw_token
      if result.user.read_attribute(:current_organization_id).blank? && result.user.default_organization.present?
        result.user.switch_current_organization!(result.user.default_organization)
      end
      session[:current_organization_id] = result.user.current_organization&.id
      result.user.update!(last_login_at: Time.current, last_login_ip: request.remote_ip, last_login_user_agent: request.user_agent)
      AuditEvent.record!(
        action: "login_succeeded",
        category: "authentication",
        result: "success",
        actor: result.user,
        target_user: result.user,
        ip_address: request.remote_ip,
        user_agent: request.user_agent,
        request_id: request.request_id
      ) rescue nil
      notify_login_security(result.user, session_record)
      render json: { status: "authenticated", user: { name: result.user.name } }, status: :ok
    when :invalid_input
      render_error(:unprocessable_content, "invalid_input", "Enter a valid email and password.", fields: result.errors)
    when :invalid_credentials
      user = Authentication::SignIn.find_user(@attributes["email"].to_s)
      user&.update!(last_failed_login_at: Time.current)
      AuditEvent.record!(
        action: "login_failed",
        category: "authentication",
        result: "failure",
        target_user: user,
        ip_address: request.remote_ip,
        user_agent: request.user_agent,
        request_id: request.request_id,
        metadata: { reason: "invalid_credentials" }
      ) rescue nil
      render_error(:unauthorized, "invalid_credentials", "Invalid username or password")
    when :unconfirmed
      user = Authentication::SignIn.find_user(@attributes["email"].to_s)
      AuditEvent.record!(
        action: "login_failed",
        category: "authentication",
        result: "failure",
        target_user: user,
        ip_address: request.remote_ip,
        user_agent: request.user_agent,
        request_id: request.request_id,
        metadata: { reason: "unconfirmed" }
      ) rescue nil
      render_error(:forbidden, "email_not_verified", "Your email is not verified. Check your inbox and verify your account, then sign in again.")
    when :locked
      user = Authentication::SignIn.find_user(@attributes["email"].to_s)
      AuditEvent.record!(
        action: "login_failed",
        category: "authentication",
        result: "denied",
        target_user: user,
        ip_address: request.remote_ip,
        user_agent: request.user_agent,
        request_id: request.request_id,
        metadata: { reason: "locked" }
      ) rescue nil
      render_error(:locked, "account_locked", "Account temporarily locked. Try again later.")
    else
      raise "Unknown authentication result"
    end
  end

  private

  # Browser session sign-in keeps CSRF protection. Test configuration can disable
  # it in the same way as the existing Rails controllers.
  def protect_against_forgery?
    super && ActionController::Base.allow_forgery_protection
  end

  def require_session_body
    @raw_body = request.delete_header(TaskPilot::SessionTransport::BODY)
    invalid_json unless @raw_body
  end

  def parse_session_body
    text = @raw_body.dup.force_encoding(Encoding::UTF_8)
    return invalid_json unless text.valid_encoding?

    @attributes = JSON.parse(text, max_nesting: 8, allow_duplicate_key: false)
    invalid_json unless @attributes.is_a?(Hash)
  rescue JSON::ParserError
    invalid_json
  end

  def invalid_json
    render_error(:bad_request, "invalid_json", "Send a valid JSON object.")
  end

  def invalid_authenticity_token
    render_error(:unprocessable_content, "invalid_authenticity_token", "Refresh the page and try again.")
  end

  def render_rate_limit_unavailable
    render_error(:service_unavailable, "rate_limit_unavailable", "Sign in is temporarily unavailable.")
  end

  def notify_login_security(user, session_record)
    prior_sessions = user.sessions.where.not(id: session_record.id)
    new_device = !prior_sessions.exists?(user_agent: session_record.user_agent, ip_address: session_record.ip_address)

    if new_device
      SecurityMailer.new_device_login(user, session_record).deliver_now
      SecurityMailer.suspicious_login(user, session_record).deliver_now
    end
  rescue StandardError => error
    Rails.logger.warn("Security notification failed (#{error.class.name})")
  end

  def handle_failure
    yield
  rescue StandardError => exception
    Rails.logger.error("Authentication API failed (#{exception.class.name})")
    render_error(:internal_server_error, "internal_error", "Sign in could not be processed.")
  end
end
