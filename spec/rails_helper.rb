require "spec_helper"

ENV["RAILS_ENV"] ||= "test"
abort "Rails specs must run in the test environment." unless ENV["RAILS_ENV"] == "test"
ENV["DATABASE_URL"] = ENV["TEST_DATABASE_URL"]

require_relative "../config/environment"
require "rspec/rails"

ActiveRecord::Migration.maintain_test_schema!

RSpec.configure do |config|
  config.fixture_paths = [ Rails.root.join("spec/fixtures") ]
  config.use_transactional_fixtures = true
  config.infer_spec_type_from_file_location!
  config.filter_rails_from_backtrace!

  config.before(type: :system) do
    driven_by :selenium, using: :headless_chrome, screen_size: [ 1400, 1000 ] do |options|
      # The Bitbucket build container runs Chromium as root.
      options.add_argument("--no-sandbox") if ENV["BITBUCKET_BUILD_NUMBER"] && Process.uid.zero?
    end
  end
end
