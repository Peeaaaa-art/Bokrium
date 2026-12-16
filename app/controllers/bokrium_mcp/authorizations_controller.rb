module BokriumMcp
  class AuthorizationsController < Doorkeeper::AuthorizationsController
    layout "bokrium_mcp/consent", only: :new
    prepend_before_action :validate_mcp_request

    private

    def validate_mcp_request
      response.headers["Cache-Control"] = "no-store"
      # Preserve the browser Origin on same-origin consent submissions without
      # leaking the authorization URL to the external OAuth callback.
      response.headers["Referrer-Policy"] = "same-origin"
      return head :not_found unless Settings.issuer
      head :bad_request unless params[:resource] == Settings.resource && params[:response_type] == "code" &&
        params[:code_challenge_method] == "S256" && params[:code_challenge].is_a?(String) &&
        params[:code_challenge].match?(/\A[A-Za-z0-9_-]{43}\z/) && (params[:response_mode].blank? || params[:response_mode] == "query") &&
        params[:state].is_a?(String) && params[:state].size.between?(1, 1024)
    end

    # Never skip consent in this integration, even for an already linked confidential client.
    def can_authorize_response? = false

    # Doorkeeper 5.9's redirect validation runs before this method. Add RFC 9207
    # issuer identification to both successful and denied authorization responses.
    def redirect_or_render(auth)
      return super unless auth.redirectable?

      uri = URI.parse(auth.redirect_uri)
      query = URI.decode_www_form(uri.query.to_s).reject { |key, _| key == "iss" }
      uri.query = URI.encode_www_form(query + [ [ "iss", Settings.issuer ] ])
      redirect_to uri.to_s, allow_other_host: true
    end
  end
end
