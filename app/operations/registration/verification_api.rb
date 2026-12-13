module Registration
  module VerificationApi
    def self.landing(_env)
      ApiEndpoint.json(200, {
        status: "instructions",
        message: "Use the trusted Task Pilot client to submit the verification code and your original password. " \
          "If you did not start registration, use the separate cancellation code."
      })
    end

    def self.confirm(env)
      ApiEndpoint.with_body(env) do |attributes|
        next invalid_input unless attributes.except("token", "password").empty?

        case VerificationSubmission.confirm(token: attributes["token"], password: attributes["password"])
        when :verified
          ApiEndpoint.json(200, { status: "verified" })
        when :unavailable
          unavailable
        else
          ApiEndpoint.error(422, "verification_failed", "Verification could not be completed.")
        end
      end
    end

    def self.resend(env)
      ApiEndpoint.with_body(env) do |attributes|
        next invalid_input unless attributes.except("email").empty?

        case VerificationSubmission.resend(attributes["email"])
        when :invalid
          invalid_input
        when :unavailable
          unavailable
        else
          ApiEndpoint.json(202, ApiEndpoint::ACCEPTED)
        end
      end
    end

    def self.cancel(env)
      ApiEndpoint.with_body(env) do |attributes|
        next invalid_input unless attributes.except("token").empty?

        Verification.cancel(token: attributes["token"])
        ApiEndpoint.json(202, { status: "accepted", message: "If eligible, the pending registration was cancelled." })
      end
    end

    def self.invalid_input
      ApiEndpoint.error(422, "invalid_input", "Check the verification fields.")
    end
    private_class_method :invalid_input

    def self.unavailable
      ApiEndpoint.error(503, "rate_limit_unavailable", "Registration is temporarily unavailable.")
    end
    private_class_method :unavailable
  end
end
