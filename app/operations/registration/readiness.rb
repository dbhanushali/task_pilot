require "net/smtp"

module Registration
  module Readiness
    # The recurring delivery job runs once a minute. A stopped queue must fail closed.
    HEARTBEAT_TTL = 3.minutes
    CONFIGURATION_ERRORS = [ RegistrationMailer::ConfigurationError, Net::SMTPAuthenticationError,
      Net::SMTPUnsupportedCommand, OpenSSL::SSL::SSLError ].freeze

    def self.ready?
      RegistrationPolicyPublication.current!
      delivery_ready?
    rescue RegistrationPolicyPublication::Unavailable
      false
    end

    def self.delivery_ready?
      RegistrationMailer.validate_configuration!
      return true unless RegistrationMailer.delivery_method == :smtp

      Rails.cache.read(heartbeat_key) == true &&
        SolidQueue::RecurringTask.exists?(key: "dispatch_registration_deliveries")
    rescue StandardError => error
      Rails.logger.error("Registration unavailable: check mail configuration, cache and queue (#{error.class.name})")
      false
    end

    # Only the scheduled job opens an SMTP session. Authenticate without sending mail.
    def self.worker_ready?
      RegistrationMailer.validate_configuration!
      return true unless RegistrationMailer.delivery_method == :smtp

      options = RegistrationMailer.smtp_settings
      smtp = Net::SMTP.new(options[:address], options[:port], starttls: :always, tls_verify: true)
      smtp.open_timeout = options[:open_timeout]
      smtp.read_timeout = options[:read_timeout]
      smtp.start(helo: options[:domain], user: options[:user_name], secret: options[:password],
        authtype: options[:authentication]) do |session|
        session.mailfrom(Rails.configuration.x.registration.from)
        session.rset
      end
      raise "Registration heartbeat write failed" unless Rails.cache.write(heartbeat_key, true, expires_in: HEARTBEAT_TTL)

      true
    rescue *CONFIGURATION_ERRORS, Net::SMTPFatalError => error
      configuration_failure(error)
    rescue StandardError => error
      Rails.logger.warn("Registration delivery probe failed: check SMTP and cache (#{error.class.name})")
      suspend
    end

    def self.configuration_failure(error)
      Rails.logger.error("Registration delivery paused: check origin, sender, SMTP credentials and TLS (#{error.class.name})")
      suspend
    end

    def self.suspend
      Rails.cache.delete(heartbeat_key)
      false
    rescue StandardError => error
      Rails.logger.error("Registration heartbeat invalidation failed (#{error.class.name})")
      false
    end

    def self.heartbeat_key
      settings = Rails.configuration.x.registration
      key = Rails.application.key_generator.generate_key("task-pilot registration readiness v1", 32)
      data = [ settings.origin, settings.from, RegistrationMailer.smtp_settings ].to_json
      "registration/v1/delivery/#{OpenSSL::HMAC.hexdigest("SHA256", key, data)}"
    end
    private_class_method :heartbeat_key
  end
end
