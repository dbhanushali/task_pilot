source "https://rubygems.org"

ruby file: ".ruby-version"

# Bundle edge Rails instead: gem "rails", github: "rails/rails", branch: "main"
gem "rails", "~> 8.1.4", ">= 8.1.4.1"
# The modern asset pipeline for Rails [https://github.com/rails/propshaft]
gem "propshaft"
# Use postgresql as the database for Active Record
gem "pg", "~> 1.1"
# Use the Puma web server [https://github.com/puma/puma]
gem "puma", ">= 5.0"
# Use JavaScript with ESM import maps [https://github.com/rails/importmap-rails]
gem "importmap-rails"
# Hotwire's SPA-like page accelerator [https://turbo.hotwired.dev]
gem "turbo-rails"
# Hotwire's modest JavaScript framework [https://stimulus.hotwired.dev]
gem "stimulus-rails"
# Build JSON APIs with ease [https://github.com/rails/jbuilder]
gem "jbuilder"

# Devise handles account registration and verification. Keep bcrypt for legacy digests.
gem "devise", "~> 5.0", ">= 5.0.4"
gem "bcrypt", "~> 3.1", ">= 3.1.22"
gem "password_blocklist", "~> 0.5.0"
# Soft deletes via acts_as_paranoid; deleted_at marks rows instead of removing them.
gem "paranoia", "~> 3.1"
# Friendly URLs for users (slugs instead of numeric ids).
gem "friendly_id", "~> 5.5"
# Audited tracks model and security-event audit history.
gem "audited", "~> 5.8"

# Windows does not include zoneinfo files, so bundle the tzinfo-data gem
gem "tzinfo-data", platforms: %i[ windows jruby ]

# Use the database-backed adapters for Rails.cache, Active Job, and Action Cable
gem "solid_cache"
gem "solid_queue"
gem "solid_cable"

# Reduces boot times through caching; required in config/boot.rb
gem "bootsnap", require: false

# Deploy this application anywhere as a Docker container [https://kamal-deploy.org]
gem "kamal", require: false

# Add HTTP asset caching/compression and X-Sendfile acceleration to Puma [https://github.com/basecamp/thruster/]
gem "thruster", require: false

# Use Active Storage variants [https://guides.rubyonrails.org/active_storage_overview.html#transforming-images]
gem "image_processing", "~> 2.3"
gem "ruby-vips", "~> 2.3"
group :development, :test do
  gem "letter_opener", "~> 1.10"
  # See https://guides.rubyonrails.org/debugging_rails_applications.html#debugging-with-the-debug-gem
  gem "debug", platforms: %i[ mri windows ], require: "debug/prelude"

  # Audits gems for known security defects (use config/bundler-audit.yml to ignore issues)
  gem "bundler-audit", require: false

  # Static analysis for security vulnerabilities [https://brakemanscanner.org/]
  gem "brakeman", require: false

  # Omakase Ruby styling [https://github.com/rails/rubocop-rails-omakase/]
  gem "rubocop-rails-omakase", require: false

  gem "bullet", "~> 8.3"
  gem "rspec-rails", "~> 8.1"
  gem "prosopite", "~> 2.1"
  gem "rswag-specs", "~> 2.17"
  gem "rswag-ui", "~> 2.17"
  gem "strong_migrations", "~> 3.0"
end

group :development do
  gem "packwerk", "~> 3.2", require: false
  gem "dotenv", "~> 3.2", require: false
  # Pretty-print Ruby objects in the Rails console and logs
  gem "awesome_print", "~> 1.9"
  # Use console on exceptions pages [https://github.com/rails/web-console]
  gem "web-console"
end

group :test do
  gem "database_cleaner-active_record", "~> 2.2", require: false
  gem "factory_bot_rails", "~> 6.5"
  gem "faker", "~> 3.5"

  # Use Capybara's Chrome 158 session-reset fix until it is released on RubyGems.
  gem "capybara", github: "teamcapybara/capybara", ref: "2171fc39b83c8711bd7d9db84785e729f4c5f466", require: false
  gem "selenium-webdriver", "~> 4.55", require: false
  gem "simplecov", "~> 1.3", require: false
end
