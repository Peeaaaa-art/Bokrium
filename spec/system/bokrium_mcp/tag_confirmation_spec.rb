require "rails_helper"

RSpec.describe "Bokrium MCP tag deletion consent", type: :system do
  let(:user) { create(:user) }
  let(:tag) { create(:user_tag, user: user) }
  let(:issuer) { "https://bokrium.test" }
  let(:application) do
    Doorkeeper::Application.create!(name: "Synthetic OAuth client", redirect_uri: "https://oauth-client.example.test/callback",
      confidential: false, scopes: "bokrium:delete")
  end
  let(:access) do
    Doorkeeper::AccessToken.create!(application: application, resource_owner_id: user.id,
      resource: "#{issuer}/mcp", expires_in: 1800, scopes: "bokrium:delete")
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

  it "issues a confirmation code only after the user submits the browser confirmation" do
    preview = BokriumMcp::Deletion.new(user).prepare("tag", tag.id, access.id)
    visit mcp_confirm_deletion_path(preview_token: preview.fetch(:preview_token))
    expect(page).to have_text("Bokrium 削除確認")
    expect(page).to have_text(tag.name)
    expect(page).not_to have_selector("textarea")
    click_button "この対象の削除・初期化を許可する"
    expect(page).to have_selector("textarea")
    expect(UserTag.exists?(tag.id)).to eq(true)
  end
end
