source "https://rubygems.org"

ruby "~> 4.0.10"

gem "rails", "~> 8.1.3", ">= 8.1.4.1"

gem "puma", "~> 8.0", ">= 8.0.4"

gem "turbo-rails"

gem "propshaft"

gem "vite_rails"

gem "view_component", ">= 4.14.0"

gem "pg"

gem "csv"

gem "pg_search"

gem "image_processing", ">= 2.0.3"
# Image Processing 2.x makes the underlying adapters optional. Keep both existing adapters.
gem "mini_magick", "~> 5.0"
gem "ruby-vips", "~> 2.0"

# JSON API構築用
gem "jbuilder"

gem "devise", "~> 5.0"
# OAuth 2.1 and remote MCP integration
gem "doorkeeper", "~> 5.9", ">= 5.9.10"
gem "mcp", "~> 1.12"

gem "devise-i18n"

gem "omniauth", ">= 2.2.0"

gem "omniauth-line"

gem "line-bot-api"

gem "omniauth-rails_csrf_protection"

gem "webauthn"

gem "rails-i18n"

gem "pagy", "~> 43.2", ">= 43.5.6"

gem "rack-rewrite"

gem "browser"

gem "aws-sdk-s3", "~> 1.213", require: false

gem "dotenv-rails"

# 高速HTML/XMLパーサ（NDL API用）
gem "nokogiri", ">= 1.19.5"

# Markdownパーサ
gem "redcarpet"

gem "stripe"

gem "tzinfo-data", platforms: [ :windows, :jruby ]

gem "solid_cache"

# 起動高速化
gem "bootsnap", require: false

group :development do
  gem "foreman"
  gem "letter_opener_web"
  gem "web-console"
  gem "dockerfile-rails"
  gem "rack-mini-profiler"
end

group :development, :test do
  gem "debug", platforms: [ :mri, :windows ], require: "debug/prelude"

  gem "brakeman", "~> 8.0", ">= 8.1.1", require: false

  gem "bundler-audit", require: false

  gem "rubocop-rails-omakase", require: false

  gem "rspec-rails"

  gem "factory_bot_rails"

  gem "bullet"
end

group :test do
  gem "capybara"

  gem "capybara-playwright-driver"

  gem "shoulda-matchers"

  gem "webmock"

  gem "rails-controller-testing"
end
