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

  def registration_message
    delivery = params.fetch(:delivery)
    origin = trusted_origin
    sender = Rails.configuration.x.registration.from.to_s
    unless sender.ascii_only? && TaskPilot::Identity::EmailAddress::FORMAT.match?(sender)
      raise ConfigurationError, "Registration mail requires a configured sender"
    end

    if delivery.kind == "verification"
      base = "#{origin.to_s.delete_suffix('/')}/register/verify"
      confirmation = Registration::Token.for(delivery, :verify)
      cancellation = Registration::Token.for(delivery, :cancel)
      subject = "Verify your Task Pilot registration"
      body = <<~TEXT
        If you started this registration, open:
        #{base}#token=#{confirmation}

        Enter the original password to confirm. If the link does not work, open
        #{base} and enter this verification code:
        #{confirmation}

        If you did not start this registration, do not enter a password.
        Use #{base}#cancel=#{cancellation}
        or enter this cancellation code on the same page:
        #{cancellation}
      TEXT
    else
      subject = "Welcome to Task Pilot"
      body = "Your email has been verified and your Task Pilot registration is complete."
    end

    headers["Message-ID"] = "<registration-#{delivery.nonce}@#{origin.host}>"
    mail(from: sender, to: delivery.email, subject: subject, body: body, content_type: "text/plain")
  end

  private

  def trusted_origin
    origin = URI.parse(Rails.configuration.x.registration.origin.to_s)
    return origin if origin.is_a?(URI::HTTPS) && origin.host.present? && origin.userinfo.nil? &&
      origin.query.nil? && origin.fragment.nil? && [ "", "/" ].include?(origin.path)

    raise ConfigurationError, "Registration mail requires a configured HTTPS origin"
  rescue URI::InvalidURIError
    raise ConfigurationError, "Registration mail requires a configured HTTPS origin"
  end
end
