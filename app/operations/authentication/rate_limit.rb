module Authentication
  module RateLimit
    SOURCE_LIMIT = 20
    SOURCE_WINDOW = 10.minutes.to_i
    ACCOUNT_LIMIT = 10
    ACCOUNT_WINDOW = 15.minutes.to_i

    def self.check(env, email)
      with_store do
        now = Time.current.to_i
        reserve("source:#{fingerprint(source_for(env))}", SOURCE_LIMIT, SOURCE_WINDOW, now) ||
          reserve("account:#{fingerprint("email:#{TaskPilot::Identity::EmailAddress.canonical(email)}")}",
            ACCOUNT_LIMIT, ACCOUNT_WINDOW, now)
      end
    end

    def self.fingerprint(value)
      key = Rails.application.key_generator.generate_key("task-pilot authentication throttle v1", 32)
      OpenSSL::HMAC.hexdigest("SHA256", key, value)
    end
    private_class_method :fingerprint

    def self.with_store
      yield
    rescue StandardError, NotImplementedError => error
      Rails.logger.warn("Authentication rate limit failed (#{error.class.name})")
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
      count = Rails.cache.increment("authentication/v1/#{scope}/#{now / seconds}", 1, expires_in: retry_after.seconds)
      return :unavailable unless count.is_a?(Integer) && count.positive?

      retry_after if count > limit
    end
    private_class_method :reserve
  end
end
