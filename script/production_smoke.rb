require "securerandom"
require "uri"

abort "Run the production smoke check from the test environment." unless Rails.env.test?

pool = ActiveRecord::Base.connection_pool
prefix = "task_pilot_smoke_#{SecureRandom.hex(8)}"
databases = %w[primary cache queue cable].to_h do |role|
  key = role == "primary" ? "DATABASE_URL" : "#{role.upcase}_DATABASE_URL"
  [ key, "#{prefix}_#{role}_test" ]
end

username = pool.with_connection { |connection| connection.select_value("SELECT session_user") }
encoded_username = URI.encode_www_form_component(username).gsub("+", "%20")
urls = databases.transform_values do |name|
  url = URI.parse(pool.db_config.url)
  url.path = "/#{name}"
  query = url.query.to_s.split("&").reject { |entry| entry.split("=", 2).first.in?(%w[database dbname username user]) }
  url.query = (query << "username=#{encoded_username}").join("&")
  url.to_s
end

environment = urls.merge(
  "RAILS_ENV" => "production",
  "BUNDLE_WITHOUT" => "development:test",
  "COVERAGE" => nil,
  "PRIMARY_DATABASE_URL" => nil,
  "SECRET_KEY_BASE" => SecureRandom.hex(64),
  "TASK_PILOT_CSP_REPORT_ONLY" => nil,
  "TASK_PILOT_DATABASE_PASSWORD" => nil,
  "TASK_PILOT_REGISTRATION_ORIGIN" => "https://task-pilot-smoke.example.test",
  "TASK_PILOT_REGISTRATION_FROM" => "registration@example.test",
  "TASK_PILOT_SMTP_ADDRESS" => "smtp.example.test",
  "TASK_PILOT_SMTP_PORT" => "587",
  "TASK_PILOT_SMTP_USERNAME" => "synthetic",
  "TASK_PILOT_SMTP_PASSWORD" => SecureRandom.hex(16),
  "TASK_PILOT_HOST" => "task-pilot-smoke.example.test"
)

begin
  system(environment, "bash", "script/with-migration-lock-timeout", "bin/rails", "db:prepare", exception: true)
  system(environment, "bash", "script/with-migration-lock-timeout", "bin/rails", "runner", "script/check_production.rb", exception: true)
ensure
  pool.with_connection do |connection|
    databases.each_value { |name| connection.execute("DROP DATABASE IF EXISTS #{connection.quote_column_name(name)}") }
  end
end
