require "ipaddr"

if Rails.env.development?
  Rails.configuration.x.registration.origin = ENV["TASK_PILOT_REGISTRATION_ORIGIN"].presence || "http://localhost:3000"
  Rails.configuration.x.registration.from = ENV["TASK_PILOT_REGISTRATION_FROM"].presence || "registration@example.test"
elsif Rails.env.test?
  Rails.configuration.x.registration.origin = "https://accounts.example.test"
  Rails.configuration.x.registration.from = "registration@example.test"
else
  Rails.configuration.x.registration.origin = ENV["TASK_PILOT_REGISTRATION_ORIGIN"]
  Rails.configuration.x.registration.from = ENV["TASK_PILOT_REGISTRATION_FROM"].presence || "registration@example.test"
end
Rails.configuration.x.registration.expiry_seconds = Integer(ENV.fetch("TASK_PILOT_VERIFICATION_EXPIRY_SECONDS", "86400"), 10)
# Proposed retention default. The lifecycle is implemented, but this seven-day
# maximum pending lifetime still needs owner approval before release.
Rails.configuration.x.registration.pending_lifetime_seconds =
  Integer(ENV.fetch("TASK_PILOT_PENDING_LIFETIME_SECONDS", "604800"), 10)
Devise.mailer_sender = Rails.configuration.x.registration.from
Rails.configuration.x.registration.trusted_proxies =
  ENV.fetch("TASK_PILOT_REGISTRATION_TRUSTED_PROXIES", "").split(",").map { |network| IPAddr.new(network.strip) }.freeze
unless Rails.configuration.x.registration.expiry_seconds.positive?
  raise ArgumentError, "TASK_PILOT_VERIFICATION_EXPIRY_SECONDS must be positive"
end
unless Rails.configuration.x.registration.pending_lifetime_seconds.positive?
  raise ArgumentError, "TASK_PILOT_PENDING_LIFETIME_SECONDS must be positive"
end
