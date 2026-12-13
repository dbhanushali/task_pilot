module Registration
  module AbuseLimit
    SOURCE_LIMIT = 10
    SOURCE_WINDOW = 600
    GLOBAL_LIMIT = 120
    GLOBAL_WINDOW = 60
    RESEND_RECIPIENT_LIMIT = 5
    RESEND_RECIPIENT_WINDOW = 1.hour.to_i
    CONFIRM_RECIPIENT_LIMIT = 5
    CONFIRM_RECIPIENT_WINDOW = 15.minutes.to_i

    def self.check(env)
      with_store do
        now = Time.current.to_i
        reserve("source:#{fingerprint(source_for(env))}", SOURCE_LIMIT, SOURCE_WINDOW, now) ||
          reserve("global", GLOBAL_LIMIT, GLOBAL_WINDOW, now)
      end
    end

    def self.resend_recipient(email)
      recipient(email, "resend", RESEND_RECIPIENT_LIMIT, RESEND_RECIPIENT_WINDOW)
    end

    def self.confirm_recipient(email)
      recipient(email, "confirm", CONFIRM_RECIPIENT_LIMIT, CONFIRM_RECIPIENT_WINDOW)
    end

    def self.recipient(email, purpose, limit, seconds)
      with_store do
        canonical = TaskPilot::Identity::EmailAddress.canonical(email)
        reserve("recipient:#{purpose}:#{fingerprint("email:#{canonical}")}", limit, seconds, Time.current.to_i)
      end
    end
    private_class_method :recipient

    def self.fingerprint(value)
      key = Rails.application.key_generator.generate_key("task-pilot registration throttle v1", 32)
      OpenSSL::HMAC.hexdigest("SHA256", key, value)
    end
    private_class_method :fingerprint

    def self.with_store
      yield
    rescue StandardError, NotImplementedError => error
      Rails.logger.warn("Registration rate limit failed (#{error.class.name})")
      :unavailable
    end
    private_class_method :with_store

    def self.source_for(env)
      peer = IPAddr.new(env.fetch("REMOTE_ADDR"))
      proxies = Rails.configuration.x.registration.trusted_proxies
      if proxies.any? { |network| network.include?(peer) }
        request = ActionDispatch::Request.new(env)
        peer = IPAddr.new(ActionDispatch::RemoteIp::GetIp.new(request, true, proxies).calculate_ip)
      end
      peer.to_s
    end
    private_class_method :source_for

    def self.reserve(scope, limit, seconds, now)
      retry_after = seconds - now % seconds
      count = Rails.cache.increment("registration/v1/#{scope}/#{now / seconds}", 1, expires_in: retry_after.seconds)
      return :unavailable unless count.is_a?(Integer) && count.positive?

      retry_after if count > limit
    end
    private_class_method :reserve
  end
end
