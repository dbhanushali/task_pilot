class ApplicationController < ActionController::Base
  # Only allow modern browsers supporting webp images, web push, badges, import maps, CSS nesting, and CSS :has.
  allow_browser versions: :modern

  # Changes to the importmap will invalidate the etag for HTML responses
  stale_when_importmap_changes

  private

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
