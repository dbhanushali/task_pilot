Rails.configuration.x.registration.origin = ENV["TASK_PILOT_REGISTRATION_ORIGIN"]
Rails.configuration.x.registration.from = ENV["TASK_PILOT_REGISTRATION_FROM"]
Rails.configuration.x.registration.expiry_seconds = Integer(ENV.fetch("TASK_PILOT_VERIFICATION_EXPIRY_SECONDS", "86400"), 10)
unless Rails.configuration.x.registration.expiry_seconds.positive?
  raise ArgumentError, "TASK_PILOT_VERIFICATION_EXPIRY_SECONDS must be positive"
end
