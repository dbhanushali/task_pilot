module Registration
  class ApiEndpoint
    ACCEPTED = { status: "accepted", message: "If eligible, check your email for next steps." }.freeze
    JSON_HEADERS = {
      "content-type" => "application/json; charset=utf-8",
      "cache-control" => "no-store",
      "referrer-policy" => "no-referrer",
      "x-content-type-options" => "nosniff",
      "content-security-policy" => "default-src 'none'; base-uri 'none'; frame-ancestors 'none'; form-action 'none'"
    }.freeze

    def self.call(env)
      with_body(env) do |attributes|
        revision = env["HTTP_IF_MATCH"]
        if revision.blank?
          error(428, "policy_revision_required", "Supply the displayed policy revision.")
        else
          signup_response(Signup.call(attributes, revision: revision))
        end
      end
    end

    def self.with_body(env)
      raw = env.delete(TaskPilot::RegistrationTransport::BODY)
      return invalid_json unless raw

      with_public_limits(env) do
        attributes = parse_object(raw)
        next invalid_json unless attributes

        yield attributes
      end
    end

    def self.with_public_limits(env)
      limit = AbuseLimit.check(env)
      if limit == :unavailable
        return error(503, "rate_limit_unavailable", "Registration is temporarily unavailable.")
      elsif limit
        return error(429, "rate_limited", "Try again later.", headers: { "retry-after" => limit.to_s })
      end

      yield
    rescue StandardError => exception
      Rails.logger.error("Registration API failed (#{exception.class.name})")
      error(500, "internal_error", "Registration could not be processed.")
    end

    def self.signup_response(result)
      case result.status
      when :accepted
        json(202, ACCEPTED)
      when :invalid
        error(422, "invalid_input", "Check the registration fields.", fields: result.errors)
      when :stale_policy
        error(412, "policy_changed", "Review the current terms and privacy notice.")
      when :policies_unavailable
        error(503, "policies_unavailable", "Registration is temporarily unavailable.")
      else
        raise "Unknown registration result"
      end
    end
    private_class_method :signup_response

    def self.error(status, code, message, fields: nil, headers: {})
      details = { code: code, message: message }
      details[:fields] = fields if fields
      json(status, { error: details }, headers)
    end

    def self.parse_object(raw)
      text = raw.dup.force_encoding(Encoding::UTF_8)
      return unless text.valid_encoding?

      object = JSON.parse(text, max_nesting: 16, allow_duplicate_key: false)
      object if object.is_a?(Hash)
    rescue JSON::ParserError
      nil
    end
    private_class_method :parse_object

    def self.invalid_json
      error(400, "invalid_json", "Send a valid JSON object.")
    end
    private_class_method :invalid_json

    def self.json(status, payload, headers = {})
      [ status, JSON_HEADERS.merge(headers), [ JSON.generate(payload) ] ]
    end
  end
end
