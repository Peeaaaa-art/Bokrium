namespace :bokrium_mcp do
  desc "Register a preconfigured OAuth client; requires an exact HTTPS redirect URI"
  task register_client: :environment do
    abort "MCP_PUBLIC_URL must be an HTTPS origin" unless BokriumMcp::Settings.issuer
    redirect = URI.parse(ENV.fetch("MCP_OAUTH_REDIRECT_URI"))
    abort "An exact HTTPS redirect URI without query or fragment is required" unless redirect.is_a?(URI::HTTPS) &&
      redirect.host.present? && redirect.userinfo.nil? && redirect.query.nil? && redirect.fragment.nil?
    app = Doorkeeper::Application.create!(name: "ChatGPT / Bokrium", redirect_uri: redirect.to_s,
      scopes: BokriumMcp::Settings::SCOPES.join(" "), confidential: false)
    puts "OAuth public client ID: #{app.uid}"
  end
end
