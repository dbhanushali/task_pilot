module TaskPilot
  class RegistrationTransport
    PATH = "/api/v1/registrations"
    VERIFICATION_PATH = "#{PATH}/verification"
    RESEND_PATH = "#{PATH}/resend"
    CANCELLATION_PATH = "#{PATH}/cancellation"
    POLICIES_PATH = "#{PATH}/policies"
    READ_PATHS = [ VERIFICATION_PATH, POLICIES_PATH, "#{POLICIES_PATH}/terms", "#{POLICIES_PATH}/privacy" ].freeze
    POST_PATHS = [ PATH, VERIFICATION_PATH, RESEND_PATH, CANCELLATION_PATH ].freeze
    VERIFICATION_FORM_PATHS = %w[/register/verify /register/resend /register/cancel /register/check-email].freeze
    BODY = "task_pilot.registration.body"
    MAX_BYTES = 16 * 1024

    def initialize(app)
      @app = app
    end

    def call(env)
      path = env["PATH_INFO"].to_s.delete_suffix("/")
      method = env["REQUEST_METHOD"]
      if VERIFICATION_FORM_PATHS.include?(path) && !env["QUERY_STRING"].to_s.empty?
        return [ 400, { "content-type" => "text/plain; charset=utf-8", "cache-control" => "no-store",
          "referrer-policy" => "no-referrer", "x-content-type-options" => "nosniff" },
          [ "Open the registration page without a query string and enter the code in the form." ] ]
      end

      if READ_PATHS.include?(path) && [ "GET", "HEAD" ].include?(method)
        return query_not_allowed unless env["QUERY_STRING"].to_s.empty?

        return @app.call(env)
      end
      return @app.call(env) unless method == "POST" && POST_PATHS.include?(path)

      endpoint = Registration::ApiEndpoint
      encoding = env["HTTP_CONTENT_ENCODING"].to_s
      unless Rack::MediaType.type(env["CONTENT_TYPE"]) == "application/json" && [ "", "identity" ].include?(encoding)
        return endpoint.error(415, "unsupported_media_type", "Send an uncompressed application/json body.")
      end
      return query_not_allowed unless env["QUERY_STRING"].to_s.empty?
      return too_large if env["CONTENT_LENGTH"].to_i > MAX_BYTES

      body = read_body(env)
      return endpoint.error(400, "invalid_json", "Send a valid JSON object.") unless body
      return too_large if body.bytesize > MAX_BYTES

      # Leave the bounded body only for the Rack endpoint. Downstream Rails
      # middleware should never parse or log registration fields as parameters.
      env[BODY] = body
      env["rack.input"] = StringIO.new
      env["CONTENT_LENGTH"] = "0"
      @app.call(env)
    end

    private

    def query_not_allowed
      Registration::ApiEndpoint.error(400, "query_not_allowed", "Send registration fields in the JSON body.")
    end

    def read_body(env)
      env["rack.input"]&.read(MAX_BYTES + 1).to_s
    rescue IOError
      nil
    end

    def too_large
      Registration::ApiEndpoint.error(413, "payload_too_large", "The registration body exceeds 16 KiB.")
    end
  end
end
