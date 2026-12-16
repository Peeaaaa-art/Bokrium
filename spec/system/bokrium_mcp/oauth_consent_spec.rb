require "rails_helper"

RSpec.describe "Bokrium MCP OAuth consent", type: :system do
  let(:user) { create(:user) }
  let(:issuer) { "https://bokrium.test" }
  let(:redirect_uri) { "https://oauth-client.example.test/callback" }
  let(:scope) { "bokrium:read bokrium:write" }
  let(:application) do
    Doorkeeper::Application.create!(name: "Test OAuth client", redirect_uri: redirect_uri,
      confidential: false, scopes: scope)
  end

  let(:auth_params) do
    { client_id: application.uid, redirect_uri: redirect_uri, response_type: "code", state: "test-state",
      scope: scope, resource: "#{issuer}/mcp",
      code_challenge: Base64.urlsafe_encode64(Digest::SHA256.digest("a" * 43), padding: false),
      code_challenge_method: "S256" }
  end

  around do |example|
    previous_url = ENV["MCP_PUBLIC_URL"]
    previous_csrf = ActionController::Base.allow_forgery_protection
    previous_origin_check = ActionController::Base.forgery_protection_origin_check
    ENV["MCP_PUBLIC_URL"] = issuer
    ActionController::Base.allow_forgery_protection = true
    ActionController::Base.forgery_protection_origin_check = true
    example.run
  ensure
    ENV["MCP_PUBLIC_URL"] = previous_url
    ActionController::Base.allow_forgery_protection = previous_csrf
    ActionController::Base.forgery_protection_origin_check = previous_origin_check
  end

  before do
    driven_by :playwright_chrome_headless
    block_remote_visual_assets
    sign_in user
  end

  it "accepts the user's consent in a browser without sending a referrer to the OAuth client" do
    page.driver.with_playwright_page do |browser_page|
      # The reserved test hostname is never an actual OAuth client service.
      callback_pattern = /^#{Regexp.escape(redirect_uri)}\?/
      browser_page.context.route(callback_pattern, ->(route, _request) { route.abort })
      browser_page.set_viewport_size({ width: 320, height: 720 })
      visit "/mcp/oauth/authorize?#{URI.encode_www_form(auth_params)}"
      expect(page).to have_text("Bokrium への接続を許可しますか？")
      expect(page).to have_text("Test OAuth client")
      expect(browser_page.evaluate("document.documentElement.scrollWidth")).to eq(320)
      [ "許可する", "拒否する" ].each do |label|
        box = browser_page.get_by_role("button", name: label).bounding_box
        expect(box.fetch("width")).to be >= 44
        expect(box.fetch("height")).to be >= 44
      end

      callback_request = nil
      consent_response = browser_page.expect_response(->(response) {
        URI.parse(response.url).path == "/mcp/oauth/authorize" && response.request.method == "POST"
      }) do
        callback_request = browser_page.expect_request(callback_pattern) do
          click_button "許可する"
        end
      end
      expect(consent_response.status).to eq(302)
      expect(consent_response.headers["referrer-policy"]).to eq("same-origin")
      callback = URI.parse(consent_response.headers.fetch("location"))
      expect(callback.host).to eq("oauth-client.example.test")
      expect(URI.decode_www_form(callback.query).to_h).to include("state" => "test-state", "iss" => issuer)
      expect(callback_request.headers).not_to have_key("referer")
    end
    expect(Doorkeeper::AccessGrant.where(application_id: application.id, resource_owner_id: user.id).count).to eq(1)
  end
end
