class RegistrationsController < ApplicationController
  DISPLAY_FIELDS = %w[name organization_name].freeze
  CONSENT_FIELDS = %w[terms_accepted privacy_acknowledged].freeze

  VERIFICATION_FAILURE = "Verification could not be completed. The link may have expired or already been used. " \
    "Request a new email to try again."

  prepend_before_action :private_response
  before_action :enforce_registration_limit, only: %i[create resend_email verify_token]
  around_action :handle_verification_failure, only: %i[resend_email verify_token]

  rescue_from RegistrationPolicyPublication::Unavailable, with: :unavailable
  rescue_from ActionController::InvalidAuthenticityToken, with: :invalid_authenticity_token

  def new
    return redirect_to dashboard_path, status: :see_other if user_signed_in?

    render_form
  end

  def create
    submitted = request.request_parameters
    attributes = submitted.except("authenticity_token", "policy_revision")
    CONSENT_FIELDS.each { |field| attributes[field] = attributes[field] == "1" }

    result = submit_signup(attributes, submitted["policy_revision"])
    case result.status
    when :accepted
      AuditEvent.record!(
        action: "registration_submitted",
        category: "authentication",
        result: "success",
        ip_address: request.remote_ip,
        user_agent: request.user_agent,
        request_id: request.request_id
      ) rescue nil
      redirect_to registration_check_email_path, status: :see_other
    when :invalid
      render_form(status: :unprocessable_content, errors: result.errors, values: attributes)
    when :stale_policy
      @notice = "Review the current terms and privacy notice before submitting again."
      render_form(status: :precondition_failed, values: attributes)
    when :policies_unavailable, :delivery_unavailable
      unavailable
    else
      render_message("Registration could not be completed", "Please try again later.", :internal_server_error)
    end
  end

  def check_email
    render_check_email
  end

  def resend_email
    case Registration::VerificationSubmission.resend(submitted("email"))
    when :invalid
      @email_error = "Enter a valid email address and try again."
      render_check_email(status: :unprocessable_content)
    when :unavailable, :delivery_unavailable
      unavailable
    else
      redirect_to registration_check_email_path, status: :see_other
    end
  end

  def verify
    render_verification
  end

  def verify_token
    return head :ok if request.head? || prefetch_request?

    # The browser link and the JSON API create action share one verification operation.
    case Registration::VerificationSubmission.confirm(token: params[:token])
    when :verified
      render :verified, formats: [ :html ]
    when :unavailable
      unavailable
    else
      @error = VERIFICATION_FAILURE
      render_verification(status: :unprocessable_content)
    end
  end

  def policy
    publication = RegistrationPolicyPublication.current!
    publication_id = params[:publication_id]
    if publication_id.present? && publication_id != publication.id.to_s
      return render_message("Policy updated", "Open the registration form to review the current documents.", :precondition_failed)
    end

    kind = params[:kind]
    text = kind == "terms" ? publication.terms_text : publication.privacy_text
    render plain: text
  end

  private

  def submit_signup(attributes, revision)
    Registration::Signup.call(attributes, revision: revision)
  rescue StandardError => exception
    Rails.logger.error("Registration form failed (#{exception.class.name})")
    Registration::Signup::Result.new(status: :failed, errors: {})
  end

  def render_form(status: :ok, errors: {}, values: {})
    return unavailable unless Registration::Readiness.delivery_ready?

    @publication = RegistrationPolicyPublication.current!
    @values = values.slice(*DISPLAY_FIELDS).transform_values { |value| String.try_convert(value).to_s.first(254) }
    @values["email"] = TaskPilot::Identity::EmailAddress.parse(values["email"]).address
    @errors = errors
    allow_form_referrer
    render :new, formats: [ :html ], status: status
  end

  def submitted(field)
    value = request.request_parameters[field]
    value.is_a?(String) ? value : nil
  end

  def render_verification(status: :ok)
    allow_form_referrer
    render :verify, formats: [ :html ], status: status
  end

  def render_check_email(status: :ok)
    allow_form_referrer
    @heading = "Verification email sent"
    @message = "A verification confirmation email has been sent to your registered email address. " \
      "Open it and follow the instructions to confirm your registration."
    @show_resend = true
    render :message, formats: [ :html ], status: status
  end

  def prefetch_request?
    [ request.headers["Sec-Purpose"], request.headers["Purpose"] ].any? { |value| value.to_s.downcase.include?("prefetch") }
  end

  def allow_form_referrer
    # Chrome sends a null Origin on native form submissions under no-referrer.
    # Same-origin permits the credential-free path only within this application.
    response.set_header("Referrer-Policy", "same-origin")
  end

  def handle_verification_failure
    yield
  rescue StandardError => exception
    Rails.logger.error("Registration verification form failed (#{exception.class.name})")
    render_message("Request could not be completed", "Please try again later.", :internal_server_error)
  end

  def private_response
    response.set_header("Cache-Control", "no-store")
    response.set_header("Referrer-Policy", "no-referrer")
    response.set_header("X-Robots-Tag", "noindex, nofollow")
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
    render_message("Request could not be completed", "Open Task Pilot from the beginning and try again.", :unprocessable_content)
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
