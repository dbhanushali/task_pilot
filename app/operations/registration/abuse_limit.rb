module Registration
  module AbuseLimit
    SOURCE_LIMIT = 10
    SOURCE_WINDOW = 600
    GLOBAL_LIMIT = 120
    GLOBAL_WINDOW = 60

    def self.check(env)
      now = Time.current.to_i
      source = source_for(env)
      key = Rails.application.key_generator.generate_key("task-pilot registration throttle v1", 32)
      fingerprint = OpenSSL::HMAC.hexdigest("SHA256", key, source)
      reserve("source:#{fingerprint}", SOURCE_LIMIT, SOURCE_WINDOW, now) ||
        reserve("global", GLOBAL_LIMIT, GLOBAL_WINDOW, now)
    rescue StandardError, NotImplementedError => error
      Rails.logger.warn("Registration rate limit failed (#{error.class.name})")
      :unavailable
    end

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
