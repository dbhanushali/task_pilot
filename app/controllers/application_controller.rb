class ApplicationController < ActionController::Base
  before_action :enforce_active_session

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
  end

  def api_request?
    request.path.start_with?("/api/")
  end

  # Allow only local paths as post-login destinations. This prevents open
  # redirects through login links or query parameters.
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
