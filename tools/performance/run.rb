require_relative "support"
abort "Test environment required" unless Rails.env.test?
TaskPilot::TestDatabase.verify!
pool = ActiveRecord::Base.connection_pool
name = "task_pilot_perf_#{SecureRandom.hex(6)}_test"
url = Performance.database_url(pool.db_config.url, name)
env = { "TEST_DATABASE_URL" => url, "PERFORMANCE_DATABASE" => name, "COVERAGE" => nil,
  "DATABASE_URL" => nil, "PRIMARY_DATABASE_URL" => nil, "SOLID_QUEUE_IN_PUMA" => nil }

pool.with_connection do |connection|
  quoted = connection.quote_column_name(name)
  connection.execute("CREATE DATABASE #{quoted}")
  begin
    system(env, "bin/rails", "db:migrate", out: "tmp/performance-migrations.log", exception: true)
    system(env, "bin/rails", "runner", "tools/performance/exercise.rb", exception: true)
  ensure
    connection.execute("DROP DATABASE #{quoted}")
  end
end
