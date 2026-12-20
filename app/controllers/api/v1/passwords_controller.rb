class Api::V1::PasswordsController < Api::V1::BaseController
  include Devise::Controllers::Helpers

  before_action :require_password_body, only: %i[create update]
  before_action :parse_password_body, only: %i[create update]

  def create
    email = @attributes["email"]
    address = TaskPilot::Identity::EmailAddress.parse(email)
    unless address.address
      return render_error(:unprocessable_content, "invalid_input", "Enter a valid email address.", fields: { "email" => "invalid_format" })
    end

    limit = Authentication::RateLimit.check(request.env, address.address)
    return render_rate_limit_unavailable if limit == :unavailable
    if limit
      response.set_header("Retry-After", limit.to_s)
      return render_error(:too_many_requests, "rate_limited", "Too many attempts. Try again later.")
    end

    User.send_reset_password_instructions(email: address.address)
    render json: { status: "accepted", message: "If eligible, check your email for next steps." }, status: :accepted
  end

  def update
    token = @attributes["reset_password_token"]
    password = @attributes["password"]
    confirmation = @attributes["password_confirmation"]

    unless token.is_a?(String) && !token.empty? && password.is_a?(String) && confirmation.is_a?(String)
      return render_error(:unprocessable_content, "invalid_input", "Enter a valid reset token and password.", fields: invalid_fields(token, password, confirmation))
    end

    user = User.reset_password_by_token(
      reset_password_token: token,
      password: password,
      password_confirmation: confirmation
    )

    if user.errors.empty? && user.persisted?
      user.sessions.each(&:revoke!)
      user.forget_me!
      session_record, raw_token = Session.create_for(user, request)
      reset_session
      session[:current_session_id] = session_record.id
      session[:current_session_token] = raw_token
      sign_in(:user, user)
      render json: { status: "password_reset", user: { name: user.name } }, status: :ok
    else
      render_error(:unprocessable_content, "invalid_input", "Reset password could not be completed.", fields: password_reset_fields(user))
    end
  end

  private

  def require_password_body
    @raw_body = request.delete_header(TaskPilot::PasswordTransport::BODY)
    invalid_json unless @raw_body
  end

  def parse_password_body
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

  def invalid_fields(token, password, confirmation)
    fields = {}
    fields["reset_password_token"] = "required" unless token.is_a?(String) && !token.empty?
    fields["password"] = "required" unless password.is_a?(String) && !password.empty?
    fields["password_confirmation"] = "required" unless confirmation.is_a?(String) && !confirmation.empty?
    fields
  end

  def password_reset_fields(user)
    user.errors.to_hash.transform_keys(&:to_s).transform_values { |messages| messages.first.to_s }
  end

  def render_rate_limit_unavailable
    render_error(:service_unavailable, "rate_limit_unavailable", "Password reset is temporarily unavailable.")
  end
end
