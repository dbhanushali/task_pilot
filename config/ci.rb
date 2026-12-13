# Run using bin/ci from the repository root.
ENV["RAILS_ENV"] = "test"
ENV["DATABASE_URL"] = ENV["TEST_DATABASE_URL"]
ENV["RUBOCOP_CACHE_ROOT"] ||= "tmp/rubocop"

CI.run do
  step "Style: Ruby and Rails", "bin/rubocop"
  step "Security: Gem audit", "bin/bundler-audit check --update --database tmp/ruby-advisory-db"
  step "Security: Importmap vulnerability audit", "bin/importmap audit"
  step "Security: Brakeman code analysis", "bin/brakeman --quiet --no-pager --exit-on-warn --exit-on-error"
  step "Rails: Zeitwerk", "bin/rails zeitwerk:check"
  step "Image processing: libvips", "bundle exec ruby -rvips -e 'puts Vips.version_string'"
  step "Database: Verify migrations on the test database", "VERIFY_MIGRATIONS=1 bin/rails db:create db:migrate db:abort_if_pending_migrations"
  step "Tests: RSpec, browser, and coverage", "COVERAGE=1 bundle exec rspec"
end
