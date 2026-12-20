module TaskPilot
  class PasswordTransport
    PATH = "/api/v1/passwords"
    BODY = "task_pilot.password.body"
    MAX_BYTES = 16 * 1024

    def initialize(app)
      @app = app
    end

    def call(env)
      return @app.call(env) unless env["PATH_INFO"].to_s == PATH && %w[POST PUT PATCH].include?(env["REQUEST_METHOD"])

      encoding = env["HTTP_CONTENT_ENCODING"].to_s
      unless Rack::MediaType.type(env["CONTENT_TYPE"]) == "application/json" && [ "", "identity" ].include?(encoding)
        return Api::V1::JsonResponse.rack_error(415, "unsupported_media_type", "Send an uncompressed application/json body.")
      end
      return query_not_allowed unless env["QUERY_STRING"].to_s.empty?
      return too_large if env["CONTENT_LENGTH"].to_i > MAX_BYTES

      body = read_body(env)
      return Api::V1::JsonResponse.rack_error(400, "invalid_json", "Send a valid JSON object.") unless body
      return too_large if body.bytesize > MAX_BYTES

      env[BODY] = body
      env["rack.input"] = StringIO.new
      env["CONTENT_LENGTH"] = "0"
      @app.call(env)
    end

    private

    def query_not_allowed
      Api::V1::JsonResponse.rack_error(400, "query_not_allowed", "Send fields in the JSON body.")
    end

    def read_body(env)
      stream = env["rack.input"]
      return unless stream

      stream.read(MAX_BYTES + 1).to_s
    rescue IOError
      nil
    end

    def too_large
      Api::V1::JsonResponse.rack_error(413, "payload_too_large", "The request body exceeds 16 KiB.")
    end
  end
end
