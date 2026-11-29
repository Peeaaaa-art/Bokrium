# System テストで JavaScript（モーダル・TipTap 等）が必要な場合は
# driven_by :playwright_chrome_headless を使用する
require "capybara/rspec"
require "capybara-playwright-driver"

Capybara.register_driver :playwright_chrome_headless do |app|
  Capybara::Playwright::Driver.new(app,
    browser_type: :chromium,
    headless: true
  )
end

Capybara.server = :puma, { Silent: true }
Capybara.default_max_wait_time = 10

# These modal tests exercise local behavior, not remote fonts or decorative images.
# WebMock isolates Rails requests; apply the same isolation to these browser assets
# so a slow CDN cannot delay Playwright's navigation/load event.
module ModalBrowserIsolation
  def block_remote_visual_assets
    page.driver.with_playwright_page do |browser_page|
      browser_page.context.route(%r{^https?://(?:fonts\.googleapis\.com|fonts\.gstatic\.com|lib\.bokrium\.com)/},
        ->(route, _request) { route.abort })
    end
  end
end

RSpec.configure do |config|
  config.include ModalBrowserIsolation, type: :system
end
