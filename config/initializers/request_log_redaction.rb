# Verification tokens travel in the link path so the Rails GET action can verify
# them without JavaScript. Keep them out of request logs.
module TaskPilot
  module RequestLogRedaction
    VERIFICATION_TOKEN_PATH = %r{\A/register/verify/[^/]+}

    def filtered_path
      super.sub(VERIFICATION_TOKEN_PATH, "/register/verify/[FILTERED]")
    end
  end
end

ActionDispatch::Request.prepend(TaskPilot::RequestLogRedaction) unless ActionDispatch::Request < TaskPilot::RequestLogRedaction
