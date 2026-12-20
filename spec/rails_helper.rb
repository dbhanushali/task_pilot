require "spec_helper"
require "zlib"

ENV["RAILS_ENV"] ||= "test"
abort "Rails specs must run in the test environment." unless ENV["RAILS_ENV"] == "test"

require_relative "../config/environment"
require "rspec/rails"
require "capybara/rspec"
require "database_cleaner/active_record"
require "prosopite"

# Keep browser failure screenshots inside the directory both CI providers publish.
Capybara.save_path = Rails.root.join("tmp/screenshots").to_s
require_relative "support/committed_registration_policy"

ActiveRecord::Migration.maintain_test_schema!

RSpec.configure do |config|
  config.fail_if_no_examples = true
  config.include FactoryBot::Syntax::Methods
  config.use_transactional_fixtures = false
  config.infer_spec_type_from_file_location!
  config.filter_rails_from_backtrace!

  config.around(:each, :n_plus_one) do |example|
    Prosopite.scan
    example.run
  ensure
    Prosopite.finish
  end

  # Replaying one example with --seed should produce the same data as the full suite.
  config.around do |example|
    previous_random = Faker::Config.random
    Faker::Config.random = Random.new(RSpec.configuration.seed ^ Zlib.crc32(example.id))
    example.run
  ensure
    Faker::Config.random = previous_random
  end

  config.before(type: :system) do
    driven_by :selenium, using: :headless_chrome, screen_size: [ 1400, 1000 ] do |options|
      # The Bitbucket build container runs Chromium as root.
      options.add_argument("--no-sandbox") if ENV["BITBUCKET_BUILD_NUMBER"] && Process.uid.zero?
    end
  end

  # Arm suite cleanup only after verifying the disposable database is empty.
  test_pool = nil
  config.before(:suite) do
    Prosopite.raise = true
    test_pool = nil
    TaskPilot::TestDatabase.verify!
    pool = ActiveRecord::Base.connection_pool
    pool.with_connection do |connection|
      tables = connection.tables - [ pool.schema_migration.table_name, pool.internal_metadata.table_name ]
      if tables.any? { |table| connection.select_value("SELECT 1 FROM #{connection.quote_table_name(table)} LIMIT 1") }
        raise TaskPilot::TestDatabase::UnsafeTarget, "RSpec needs an empty disposable test database. Existing rows were preserved."
      end
    end
    DatabaseCleaner.clean_with(:truncation)
    test_pool = pool
  end

  verify_target = lambda do
    raise TaskPilot::TestDatabase::UnsafeTarget unless Rails.env.test? && ActiveRecord::Base.connection_pool.equal?(test_pool)

    TaskPilot::TestDatabase.verify!(test_pool)
  end

  # Capybara has selected its driver by now. Separate connections need committed writes.
  config.before do |example|
    browser = %i[feature system].include?(example.metadata[:type]) && Capybara.current_driver != :rack_test
    strategy = browser || example.metadata[:committed_db] ? :truncation : :transaction
    DatabaseCleaner.strategy = strategy
    DatabaseCleaner.start
    @database_strategy = strategy
  end

  config.append_after do
    next unless @database_strategy

    verify_target.call if @database_strategy == :truncation
    DatabaseCleaner.clean
  end

  config.after(:suite) do
    if test_pool
      verify_target.call
      DatabaseCleaner.clean_with(:truncation)
    end
  end
end
