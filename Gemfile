source "https://rubygems.org"

gem "rails", "~> 8.1.3"
gem "pg", "~> 1.5"
gem "puma", "~> 6.0"

# Auth
gem "jwt", "~> 2.8"
gem "attr_encrypted", "~> 4.0"

# AI
gem "ruby-openai", "~> 7.0"

# HTTP client
gem "faraday", "~> 2.9"
gem "faraday-retry", "~> 2.2"

# File processing
gem "pdf-reader", "~> 2.12"
gem "docx", "~> 0.10"

# Background jobs
gem "solid_cache"
gem "solid_queue"
gem "solid_cable"

# API / security
gem "rack-cors", "~> 2.0"
gem "rack-attack", "~> 6.7"

# Observability
gem "lograge", "~> 0.14"

# Pagination
gem "kaminari", "~> 1.2"

# Infrastructure
gem "bootsnap", require: false
gem "kamal", require: false
gem "thruster", require: false
gem "tzinfo-data", platforms: %i[ windows jruby ]

group :development, :test do
  gem "debug", platforms: %i[ mri windows ], require: "debug/prelude"
  gem "bundler-audit", require: false
  gem "brakeman", require: false
  gem "rubocop-rails-omakase", require: false
  gem "rspec-rails", "~> 7.0"
  gem "factory_bot_rails", "~> 6.4"
  gem "faker", "~> 3.3"
end

group :test do
  gem "shoulda-matchers", "~> 6.2"
  gem "webmock", "~> 3.23"
  gem "vcr", "~> 6.2"
  gem "simplecov", require: false
  gem "timecop", "~> 0.9"
end

group :development do
  # annotate ~3.2 incompatible with Rails 8 — omitted
end
