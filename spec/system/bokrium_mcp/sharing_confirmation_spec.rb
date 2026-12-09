require "rails_helper"

RSpec.describe "Bokrium MCP memo sharing consent", type: :system do
  let(:user) { create(:user) }
  let(:memo) { create(:memo, user: user, book: create(:book, user: user), visibility: Memo::VISIBILITY[:only_me]) }
  let(:issuer) { "https://bokrium.test" }
  let(:application) do
    Doorkeeper::Application.create!(name: "Synthetic OAuth client", redirect_uri: "https://oauth-client.example.test/callback",
      confidential: false, scopes: "bokrium:write")
  end
  let(:access) do
    Doorkeeper::AccessToken.create!(application: application, resource_owner_id: user.id,
      resource: "#{issuer}/mcp", expires_in: 1800, scopes: "bokrium:write")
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

  it "issues a confirmation code after a normal same-origin consent submission without changing visibility" do
    preview = BokriumMcp::MemoSharing.new(user).prepare(memo.id, "link_only", access.id)
    visit mcp_confirm_sharing_path(preview_token: preview.fetch(:preview_token))
    expect(page).to have_text("Bokrium メモ共有確認")
    expect(page).not_to have_selector("textarea")
    click_button "このメモの共有設定を許可する"
    expect(page).to have_selector("textarea")
    expect(memo.reload.shared?).to eq(false)
  end
end
