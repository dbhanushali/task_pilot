require "ipaddr"

if Rails.env.local?
  Rails.configuration.x.registration.origin = "https://accounts.example.test"
  Rails.configuration.x.registration.from = "registration@example.test"
else
  Rails.configuration.x.registration.origin = ENV["TASK_PILOT_REGISTRATION_ORIGIN"]
  Rails.configuration.x.registration.from = ENV["TASK_PILOT_REGISTRATION_FROM"]
end
Rails.configuration.x.registration.expiry_seconds = Integer(ENV.fetch("TASK_PILOT_VERIFICATION_EXPIRY_SECONDS", "86400"), 10)
Rails.configuration.x.registration.trusted_proxies =
  ENV.fetch("TASK_PILOT_REGISTRATION_TRUSTED_PROXIES", "").split(",").map { |network| IPAddr.new(network.strip) }.freeze
unless Rails.configuration.x.registration.expiry_seconds.positive?
  raise ArgumentError, "TASK_PILOT_VERIFICATION_EXPIRY_SECONDS must be positive"
end
