module BokriumMcp
  module Settings
    SCOPES = %w[bokrium:read bokrium:write bokrium:delete offline_access].freeze
    module_function

    def issuer
      value = ENV["MCP_PUBLIC_URL"].to_s
      uri = URI.parse(value)
      return unless uri.is_a?(URI::HTTPS) && uri.host.present? && uri.userinfo.nil? &&
        uri.query.nil? && uri.fragment.nil? && [ "", "/" ].include?(uri.path)

      value.delete_suffix("/")
    rescue URI::InvalidURIError
      nil
    end

    def resource
      "#{issuer}/mcp" if issuer
    end

    def metadata_url
      "#{issuer}/.well-known/oauth-protected-resource/mcp" if issuer
    end

    def eligible_user?(user)
      user&.active_for_authentication? && user.email != (ENV["GUEST_USER_EMAIL"].presence || "guest@example.com")
    end

    def challenge(scope, error: nil)
      [ %(Bearer resource_metadata="#{metadata_url}"), %(scope="#{scope}"), (%(error="#{error}") if error) ].compact.join(", ")
    end
  end
end
