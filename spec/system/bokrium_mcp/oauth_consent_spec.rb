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
    callback_referer = nil
    page.driver.with_playwright_page do |browser_page|
      # Never navigate to an external service during the test.
      browser_page.context.route("#{redirect_uri}?**", ->(route, request) {
        callback_referer = request.headers["referer"]
        route.fulfill(status: 200, contentType: "text/plain", body: "Test callback received")
      })
    end
    visit "/mcp/oauth/authorize?#{URI.encode_www_form(auth_params)}"
    expect(page).to have_text("Bokrium への接続を許可しますか？")
    expect(page).to have_text("Test OAuth client")
    click_button "許可する"
    expect(page).to have_text("Test callback received")
    callback = URI.parse(page.current_url)
    expect(callback.host).to eq("oauth-client.example.test")
    expect(URI.decode_www_form(callback.query).to_h).to include("state" => "test-state", "iss" => issuer)
    expect(callback_referer).to be_nil
    expect(Doorkeeper::AccessGrant.where(application_id: application.id, resource_owner_id: user.id).count).to eq(1)
  end
end
