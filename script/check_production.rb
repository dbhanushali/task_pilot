abort "Production checks require the production environment." unless Rails.env.production?

tables = { "primary" => nil, "cache" => "solid_cache_entries", "queue" => "solid_queue_jobs", "cable" => "solid_cable_messages" }
ActiveRecord::Base.configurations.configs_for(env_name: "production").each do |config|
  ActiveRecord::Tasks::DatabaseTasks.with_temporary_connection(config) do |connection|
    abort "Wrong smoke database for #{config.name}." unless connection.select_value("SELECT current_database()") == config.database
    abort "Migration lock timeout is missing." unless connection.select_value("SHOW lock_timeout") == "10s"

    table = tables.fetch(config.name)
    abort "#{config.name} database schema is missing." if table && !connection.table_exists?(table)
  end
end

request = Rack::MockRequest.new(Rails.application)
host = ENV.fetch("TASK_PILOT_HOST")
RegistrationMailer.validate_configuration!
abort "Unexpected registration SMTP configuration." unless RegistrationMailer.smtp_settings[:address] == "smtp.example.test"
abort "Registration accepted a missing worker heartbeat." if Registration::Readiness.delivery_ready?
puts "Registration SMTP configuration validated and missing worker rejected without sending mail."
health = request.get("http://internal-container/up")
abort "The proxy health probe did not return 200." unless health.status == 200
abort "The health response lacks an enforced CSP." unless health["content-security-policy"]&.include?("script-src 'self' 'nonce-")
abort "An untrusted host was accepted." unless request.get("https://untrusted.example.test/robots.txt", "HTTP_HOST" => "untrusted.example.test").status == 403
robots = request.get("https://#{host}/robots.txt", "HTTP_HOST" => host)
abort "Mutable public files must revalidate." unless robots.status == 200 && robots["cache-control"] == "no-cache"

puts "Production preparation, database roles, lock timeout, and HTTP protections passed."
