module TaskPilot
  class RegistrationTransport
    PATH = "/api/v1/registrations"
    BODY = "task_pilot.registration.body"
    MAX_BYTES = 16 * 1024

    def initialize(app)
      @app = app
    end

    def call(env)
      return @app.call(env) unless env["REQUEST_METHOD"] == "POST" && [ PATH, "#{PATH}/" ].include?(env["PATH_INFO"])

      endpoint = Registration::ApiEndpoint
      encoding = env["HTTP_CONTENT_ENCODING"].to_s
      unless Rack::MediaType.type(env["CONTENT_TYPE"]) == "application/json" && [ "", "identity" ].include?(encoding)
        return endpoint.error(415, "unsupported_media_type", "Send an uncompressed application/json body.")
      end
      return endpoint.error(400, "query_not_allowed", "Send registration fields in the JSON body.") unless env["QUERY_STRING"].to_s.empty?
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
