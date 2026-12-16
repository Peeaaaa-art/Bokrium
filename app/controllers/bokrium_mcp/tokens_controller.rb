module BokriumMcp
  class TokensController < Doorkeeper::TokensController
    prepend_before_action { head :not_found unless Settings.issuer }
    before_action :validate_resource, only: :create

    # Serialize issuance and voluntary revocation for this user.
    def create
      @resource_owner.with_lock do
        return render json: { error: "invalid_grant" }, status: :bad_request unless Settings.eligible_user?(@resource_owner)
        super
      end
    end

    private

    def validate_resource
      response.headers["Cache-Control"] = "no-store"
      response.headers["Pragma"] = "no-cache"
      return render json: { error: "invalid_target" }, status: :bad_request unless params[:resource] == Settings.resource

      grant = case params[:grant_type]
      when "authorization_code"
        Doorkeeper::AccessGrant.by_token(params[:code].to_s)
      when "refresh_token"
        previous = Doorkeeper::AccessToken.by_refresh_token(params[:refresh_token].to_s)
        previous if previous && previous.scopes.include?("offline_access") && previous.created_at >= previous.mcp_refresh_idle_days.days.ago
      else
        return render json: { error: "unsupported_grant_type" }, status: :bad_request
      end
      @resource_owner = User.find_by(id: grant.resource_owner_id) if grant && grant.resource == Settings.resource
      return if Settings.eligible_user?(@resource_owner)

      render json: { error: "invalid_grant" }, status: :bad_request
    end
  end
end
