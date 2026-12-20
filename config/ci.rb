# Run using bin/ci from the repository root.
ENV["RAILS_ENV"] = "test"
ENV["VERIFY_MIGRATIONS"] = "1"
ENV["RUBOCOP_CACHE_ROOT"] ||= "tmp/rubocop"
# Match hosted CI: allow repository-only builds while still enforcing every changed Ruby file.
ENV["COVERAGE_PREFLIGHT"] ||= "1"

CI.run do
  step "Style: Ruby and Rails", "bin/rubocop"
  step "Security: Gem audit", "bin/bundler-audit check --update --database tmp/ruby-advisory-db"
  step "Security: Cleanup dependencies", "bin/bundler-audit check --gemfile-lock tools/cleanup/Gemfile.lock --database tmp/ruby-advisory-db"
  step "Security: Importmap vulnerability audit", "bin/importmap audit"
  step "Security: Brakeman code analysis", "bin/brakeman --quiet --no-pager --exit-on-warn --exit-on-error"

  step "Architecture: Packwerk validate", "bin/packwerk validate"
  step "Architecture: Packwerk check", "bin/packwerk check"
  step "Rails: Zeitwerk", "bin/rails zeitwerk:check"
  step "Image processing: libvips", "bundle exec ruby -rvips -e 'puts Vips.version_string'"
  step "Database: Verify migrations and schema", "bin/rails db:create db:migrate db:abort_if_pending_migrations && bin/rails runner script/verify_schema.rb"
  step "API: Check generated Swagger contract", "CHECK_OPENAPI=1 bundle exec rspec spec/api --order defined --format Rswag::Specs::SwaggerFormatter && diff -u swagger/v1/openapi.json tmp/swagger/v1/openapi.json"
  step "Tests: RSpec, browser, and coverage", "COVERAGE=1 bundle exec rspec"
  step "Production: Verify database preparation and HTTP protections", "bin/rails runner script/production_smoke.rb"
end
