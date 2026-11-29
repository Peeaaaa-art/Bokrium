module BokriumMcp
  class MetadataController < ActionController::API
    before_action { head :not_found unless Settings.issuer }

    def resource
      render json: { resource: Settings.resource, authorization_servers: [ Settings.issuer ],
                     scopes_supported: Settings::SCOPES, bearer_methods_supported: [ "header" ] }
    end

    def authorization_server
      render json: { issuer: Settings.issuer, authorization_endpoint: "#{Settings.issuer}/mcp/oauth/authorize",
                     token_endpoint: "#{Settings.issuer}/mcp/oauth/token", revocation_endpoint: "#{Settings.issuer}/mcp/oauth/revoke",
                     response_types_supported: [ "code" ], grant_types_supported: [ "authorization_code", "refresh_token" ],
                     code_challenge_methods_supported: [ "S256" ], scopes_supported: Settings::SCOPES,
                     token_endpoint_auth_methods_supported: [ "none", "client_secret_basic", "client_secret_post" ],
                     authorization_response_iss_parameter_supported: true }
    end
  end
end
