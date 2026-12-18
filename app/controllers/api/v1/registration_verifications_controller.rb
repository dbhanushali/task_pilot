class Api::V1::RegistrationVerificationsController < Api::V1::RegistrationBaseController
  skip_before_action :enforce_registration_limit, only: :show

  def show
    render json: {
      status: "instructions",
      message: "Open the verification link sent to your email, or use a trusted Task Pilot client to submit " \
        "the verification token. Confirming your email does not sign you in."
    }
  end

  def create
    return invalid_input unless attributes.except("token").empty?

    case Registration::VerificationSubmission.confirm(token: attributes["token"])
    when :verified
      render json: { status: "verified" }
    when :unavailable
      rate_limit_unavailable
    else
      render_error(:unprocessable_content, "verification_failed", "Verification could not be completed.")
    end
  end

  def resend
    return invalid_input unless attributes.except("email").empty?

    case Registration::VerificationSubmission.resend(attributes["email"])
    when :invalid
      invalid_input
    when :delivery_unavailable
      delivery_unavailable
    when :unavailable
      rate_limit_unavailable
    else
      render_accepted
    end
  end

  private

  def invalid_input
    render_error(:unprocessable_content, "invalid_input", "Check the verification fields.")
  end
end
