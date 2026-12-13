require "spec_helper"
require "zlib"

ENV["RAILS_ENV"] ||= "test"
abort "Rails specs must run in the test environment." unless ENV["RAILS_ENV"] == "test"

require_relative "../config/environment"
require "rspec/rails"
require_relative "support/committed_registration_policy"

ActiveRecord::Migration.maintain_test_schema!

RSpec.configure do |config|
  config.fail_if_no_examples = true
  config.include FactoryBot::Syntax::Methods
  config.use_transactional_fixtures = true
  config.infer_spec_type_from_file_location!
  config.filter_rails_from_backtrace!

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
end
