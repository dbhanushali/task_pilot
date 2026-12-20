require "devise/orm/active_record"

Devise.setup do |config|
  # The registration adapters never authenticate a request or create a session.
  config.params_authenticatable = false
  config.http_authenticatable = false
  config.allow_unconfirmed_access_for = 0.days
  config.reconfirmable = false
  config.password_length = 8..128
  config.remember_for = 2.weeks
  config.extend_remember_period = false
  config.rememberable_options = { same_site: :lax }
  config.reset_password_within = 6.hours
  config.send_password_change_notification = true
  config.sign_in_after_reset_password = true

  # Keep delivery case. EmailAddress and the unique index own identity matching.
  config.case_insensitive_keys = []
  config.strip_whitespace_keys = []
end
