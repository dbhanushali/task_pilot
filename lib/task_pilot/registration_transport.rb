module TaskPilot
  class RegistrationTransport
    PATH = "/api/v1/registrations"
    VERIFICATION_PATH = "#{PATH}/verification"
    RESEND_PATH = "#{PATH}/resend"
    POLICIES_PATH = "#{PATH}/policies"
    READ_PATHS = [ VERIFICATION_PATH, POLICIES_PATH, "#{POLICIES_PATH}/terms", "#{POLICIES_PATH}/privacy" ].freeze
    POST_PATHS = [ PATH, VERIFICATION_PATH, RESEND_PATH ].freeze
    FORM_PATHS = %w[/register /register/verify /register/resend /register/check-email].freeze
    VERIFICATION_TOKEN_PATH = %r{\A/register/verify/[^/]+\z}
    BODY = "task_pilot.registration.body"
    MAX_BYTES = 16 * 1024
    FORM_HEADERS = {
      "content-type" => "text/plain; charset=utf-8", "cache-control" => "no-store",
      "referrer-policy" => "no-referrer", "x-content-type-options" => "nosniff"
    }.freeze

    def initialize(app)
      @app = app
    end

    def call(env)
      path = env["PATH_INFO"].to_s.squeeze("/").delete_suffix("/")
      method = env["REQUEST_METHOD"]
      if (FORM_PATHS.include?(path) || VERIFICATION_TOKEN_PATH.match?(path)) && !env["QUERY_STRING"].to_s.empty?
        return form_response(400, "Open the registration page without a query string.")
      end

      if method == "POST" && FORM_PATHS.include?(path)
        # Bound native form submissions before Rails parses parameters. A normal
        # form body, including its CSRF field, fits well inside this limit.
        return form_response(413, "The registration form submission is too large.") if env["CONTENT_LENGTH"].to_i > MAX_BYTES

        body = read_body(env)
        return form_response(413, "The registration form submission is too large.") unless body
        return form_response(413, "The registration form submission is too large.") if body.bytesize > MAX_BYTES

        # Parse exactly the bytes that were bounded, even when the client
        # omitted or misreported its declared length.
        env["rack.input"] = StringIO.new(body)
        env["CONTENT_LENGTH"] = body.bytesize.to_s
        return @app.call(env)
      end

      if READ_PATHS.include?(path) && [ "GET", "HEAD" ].include?(method)
        return query_not_allowed unless env["QUERY_STRING"].to_s.empty?

        return @app.call(env)
      end
      return @app.call(env) unless method == "POST" && POST_PATHS.include?(path)

      encoding = env["HTTP_CONTENT_ENCODING"].to_s
      unless Rack::MediaType.type(env["CONTENT_TYPE"]) == "application/json" && [ "", "identity" ].include?(encoding)
        return Api::V1::JsonResponse.rack_error(415, "unsupported_media_type", "Send an uncompressed application/json body.")
      end
      return query_not_allowed unless env["QUERY_STRING"].to_s.empty?
      return too_large if env["CONTENT_LENGTH"].to_i > MAX_BYTES

      body = read_body(env)
      return Api::V1::JsonResponse.rack_error(400, "invalid_json", "Send a valid JSON object.") unless body
      return too_large if body.bytesize > MAX_BYTES

      # Leave the bounded body only for the API controller. Downstream Rails
      # middleware should never parse or log registration fields as parameters.
      env[BODY] = body
      env["rack.input"] = StringIO.new
      env["CONTENT_LENGTH"] = "0"
      @app.call(env)
    end

    private

    def query_not_allowed
      Api::V1::JsonResponse.rack_error(400, "query_not_allowed", "Send registration fields in the JSON body.")
    end

    def read_body(env)
      env["rack.input"]&.read(MAX_BYTES + 1).to_s
    rescue IOError
      nil
    end

    def too_large
      Api::V1::JsonResponse.rack_error(413, "payload_too_large", "The registration body exceeds 16 KiB.")
    end

    def form_response(status, message)
      # Downstream middleware (for example Rack::Runtime) may add its own keys.
      [ status, FORM_HEADERS.dup, [ message ] ]
    end
  end
end
