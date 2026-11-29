# OAuth clients are provisioned by the operator, not registered by users or anonymously.
Doorkeeper.configure do
  orm :active_record
  resource_owner_authenticator do
    user = warden.authenticate!(scope: :user)
    if BokriumMcp::Settings.eligible_user?(user)
      user
    else
      head :forbidden
      nil
    end
  end
  grant_flows %w[authorization_code]
  force_pkce
  pkce_code_challenge_methods %w[S256]
  authorization_code_expires_in 5.minutes
  access_token_expires_in 30.minutes
  default_scopes "bokrium:read"
  optional_scopes "bokrium:write", "bokrium:delete", "offline_access"
  enforce_configured_scopes
  custom_access_token_attributes [ :resource ]
  hash_token_secrets
  hash_application_secrets
  allow_token_introspection false
  # Explicit consent for ongoing access. Doorkeeper rotates the refresh token
  # immediately (there is deliberately no previous_refresh_token column).
  use_refresh_token do |context|
    context.scopes.include?("offline_access")
  end
end
