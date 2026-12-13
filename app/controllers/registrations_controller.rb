class RegistrationsController < ApplicationController
  DISPLAY_FIELDS = %w[name organization_name email].freeze
  CONSENT_FIELDS = %w[terms_accepted privacy_acknowledged].freeze

  prepend_before_action :private_response
  before_action :enforce_registration_limit, only: :create

  rescue_from RegistrationPolicyPublication::Unavailable, with: :unavailable
  rescue_from ActionController::InvalidAuthenticityToken, with: :invalid_authenticity_token

  def new
    render_form
  end

  def create
    submitted = request.request_parameters
    attributes = submitted.except("authenticity_token", "policy_revision")
    @values = attributes.slice(*DISPLAY_FIELDS).transform_values { |value| String.try_convert(value).to_s.first(254) }
    CONSENT_FIELDS.each { |field| attributes[field] = attributes[field] == "1" }

    result = submit_signup(attributes, submitted["policy_revision"])
    case result.status
    when :accepted
      redirect_to registration_check_email_path, status: :see_other
    when :invalid
      render_form(status: :unprocessable_content, errors: result.errors)
    when :stale_policy
      @notice = "Review the current terms and privacy notice before submitting again."
      render_form(status: :precondition_failed)
    when :policies_unavailable
      unavailable
    else
      render_message("Registration could not be completed", "Please try again later.", :internal_server_error)
    end
  end

  def check_email
    @heading = "Check your email"
    @message = "If eligible, check your email for next steps."
    render :message, formats: [ :html ]
  end

  def policy
    publication = RegistrationPolicyPublication.current!
    unless request.path_parameters.fetch(:publication_id) == publication.id.to_s
      return render_message("Policy updated", "Open the registration form to review the current documents.", :precondition_failed)
    end

    text = request.path_parameters.fetch(:kind) == "terms" ? publication.terms_text : publication.privacy_text
    render plain: text
  end

  private

  def submit_signup(attributes, revision)
    Registration::Signup.call(attributes, revision: revision)
  rescue StandardError => exception
    Rails.logger.error("Registration form failed (#{exception.class.name})")
    Registration::Signup::Result.new(status: :failed, errors: {})
  end

  def render_form(status: :ok, errors: {})
    @publication = RegistrationPolicyPublication.current!
    @values ||= {}
    @errors = errors
    render :new, formats: [ :html ], status: status
  end

  def private_response
    response.set_header("Cache-Control", "no-store")
    response.set_header("Referrer-Policy", "no-referrer")
  end

  def enforce_registration_limit
    limit = Registration::AbuseLimit.check(request.env)
    if limit == :unavailable
      unavailable
    elsif limit
      response.set_header("Retry-After", limit.to_s)
      render_message("Too many requests", "Wait a few minutes before trying again.", :too_many_requests)
    end
  end

  def invalid_authenticity_token
    render_message("Registration could not be submitted", "Open the registration form and try again.", :unprocessable_content)
  end

  def unavailable
    render_message("Registration is temporarily unavailable", "Please try again later.", :service_unavailable)
  end

  def render_message(heading, message, status)
    @heading = heading
    @message = message
    render :message, formats: [ :html ], status: status
  end
end
