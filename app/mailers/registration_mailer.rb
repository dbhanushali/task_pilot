class RegistrationMailer < ApplicationMailer
  class ConfigurationError < StandardError; end

  def self.deliver_record!(delivery)
    message = with(delivery: delivery).registration_message.message
    raise ConfigurationError, "Registration mail delivery is disabled" unless message.perform_deliveries

    # The standard Action Mailer delivery event includes the complete MIME body.
    # Use the configured Mail transport without publishing that body as telemetry.
    message.delivery_handler = nil
    message.raise_delivery_errors = true
    message.deliver
  end

  def self.validate_configuration!
    raise ConfigurationError, "Registration mail delivery is disabled" unless perform_deliveries

    origin = trusted_origin
    sender = Rails.configuration.x.registration.from.to_s
    unless sender.ascii_only? && sender.bytesize <= TaskPilot::Identity::EmailAddress::MAX_LENGTH &&
        TaskPilot::Identity::EmailAddress::FORMAT.match?(sender)
      raise ConfigurationError, "Registration mail requires a configured sender"
    end
    return origin if Rails.env.local? && delivery_method == :test
    return origin if development_preview?

    smtp = smtp_settings
    unless delivery_method == :smtp && smtp.values_at(:address, :domain, :user_name, :password).all?(&:present?) &&
        (1..65535).cover?(smtp[:port]) && smtp[:enable_starttls] == true && smtp[:openssl_verify_mode] == "peer"
      raise ConfigurationError, "Registration requires authenticated SMTP with verified STARTTLS"
    end
    unless origin.host == smtp[:domain] && origin.port == 443
      raise ConfigurationError, "Registration origin must match the public application host"
    end
    origin
  end

  def registration_message
    delivery = params.fetch(:delivery)
    origin = self.class.validate_configuration!
    sender = Rails.configuration.x.registration.from

    headers["Message-ID"] = "<registration-#{delivery.nonce}@#{origin.host}>"

    if delivery.kind == "verification"
      base = "#{origin.to_s.delete_suffix('/')}/register/verify"
      confirmation = Registration::Token.for(delivery, :verify)
      @verification_url = "#{base}#token=#{confirmation}"
      subject = "Verify your Task Pilot registration"
      mail(from: sender, to: delivery.email, subject: subject) do |format|
        format.text
        format.html
      end
    else
      subject = "Welcome to Task Pilot"
      body = "Your email has been verified and your Task Pilot registration is complete."
      mail(from: sender, to: delivery.email, subject: subject, body: body, content_type: "text/plain")
    end
  end

  def self.development_preview?
    Rails.env.development? && delivery_method == :letter_opener
  end

  def self.trusted_origin
    origin = URI.parse(Rails.configuration.x.registration.origin.to_s)
    if development_preview?
      unless origin.to_s.match?(%r{\Ahttps?://(?:localhost|127\.0\.0\.1)(?::\d+)?/?\z}) && (1..65535).cover?(origin.port)
        raise ConfigurationError, "Registration preview requires a loopback origin"
      end
      return origin
    end
    return origin if origin.is_a?(URI::HTTPS) && origin.host.present? && origin.userinfo.nil? &&
      origin.query.nil? && origin.fragment.nil? && [ "", "/" ].include?(origin.path)

    raise ConfigurationError, "Registration mail requires a configured HTTPS origin"
  rescue URI::InvalidURIError
    raise ConfigurationError, "Registration mail requires a configured HTTPS origin"
  end
  private_class_method :trusted_origin
end
