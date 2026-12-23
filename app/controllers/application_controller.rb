class ApplicationController < ActionController::Base
  class NotAuthorizedError < StandardError; end

  before_action :enforce_active_session
  rescue_from NotAuthorizedError, with: :handle_not_authorized
  helper_method :policy, :policy_scope, :current_organization, :available_organizations, :current_organization_id

  # Only allow modern browsers supporting webp images, web push, badges, import maps, CSS nesting, and CSS :has.
  allow_browser versions: :modern

  # Changes to the importmap will invalidate the etag for HTML responses
  stale_when_importmap_changes

  private

  def enforce_active_session
    return unless user_signed_in?

    record = Session.find_active(session[:current_session_id], session[:current_session_token])
    if record.nil? && session[:current_session_id].blank? && session[:current_session_token].blank?
      record, raw_token = Session.create_for(current_user, request)
      session[:current_session_id] = record.id
      session[:current_session_token] = raw_token
    end

    unless record
      sign_out(:user)
      reset_session
      if api_request?
        render json: { error: { code: "session_expired", message: "Your session has expired." } }, status: :unauthorized and return
      end

      redirect_to login_path, status: :see_other and return
    end

    record.touch!
    if user_signed_in?
      session[:current_organization_id] = current_organization&.id
    end
  end

  def api_request?
    request.path.start_with?("/api/")
  end

  def authorize(record, action = nil)
    action ||= "#{action_name}?"
    policy = policy(record)
    raise NotAuthorizedError unless policy.public_send(action)

    record
  end

  def policy(record)
    "#{record.class}Policy".constantize.new(current_user, record)
  end

  def policy_scope(scope)
    "#{scope.name}Policy::Scope".constantize.new(current_user, scope).resolve
  end

  private

  def current_organization
    return nil unless user_signed_in?

    user = begin
      current_user
    rescue Devise::MissingWarden
      nil
    end
    user.try(:current_organization)
  end

  def current_organization_id
    current_organization&.id
  end

  def available_organizations
    return Organization.none unless user_signed_in?

    user = begin
      current_user
    rescue Devise::MissingWarden
      nil
    end
    user.try(:accessible_organizations) || Organization.none
  end

  def handle_not_authorized
    AuditEvent.record!(
      action: "access_denied",
      category: "authorization",
      result: "denied",
      actor: (current_user rescue nil),
      target_user: (current_user rescue nil),
      ip_address: request.remote_ip,
      user_agent: request.user_agent,
      request_id: request.request_id,
      metadata: { path: request.path, controller: controller_name, action: action_name }
    )
    if api_request?
      render json: { error: { code: "forbidden", message: "You are not authorized to perform this action." } }, status: :forbidden
    else
      redirect_to(user_signed_in? ? dashboard_path : login_path, status: :see_other, alert: "You are not authorized to perform this action.")
    end
  rescue StandardError => error
    Rails.logger.warn("Audit event failed (#{error.class.name})")
    if api_request?
      render json: { error: { code: "forbidden", message: "You are not authorized to perform this action." } }, status: :forbidden
    else
      redirect_to(user_signed_in? ? dashboard_path : login_path, status: :see_other, alert: "You are not authorized to perform this action.")
    end
  end

  # Allow only local paths as post-login destinations. This prevents open
  # redirects through login links or query parameters.
  def recently_authenticated?
    record = Session.find_active(session[:current_session_id], session[:current_session_token])
    record.present? && record.created_at >= 15.minutes.ago
  end
  helper_method :recently_authenticated?

  def safe_redirect_path(value)
    return nil unless value.is_a?(String)
    value = value.strip
    return nil if value.empty?
    return nil if value.match?(/[\r\n]/)

    uri = URI.parse(value)
    return nil if uri.scheme.present? || uri.host.present? || uri.port.present?
    path = uri.path.to_s
    return nil unless path.start_with?("/")
    return nil if path.start_with?("//")

    path + (uri.query.present? ? "?#{uri.query}" : "")
  rescue URI::InvalidURIError
    nil
  end
end
