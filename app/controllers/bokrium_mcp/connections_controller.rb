module BokriumMcp
  class ConnectionsController < ApplicationController
    before_action :authenticate_user!
    before_action { head :not_found unless Settings.issuer }

    def show; end

    def destroy
      current_user.with_lock do
        Doorkeeper::AccessGrant.where(resource_owner_id: current_user.id, revoked_at: nil).update_all(revoked_at: Time.current)
        Doorkeeper::AccessToken.where(resource_owner_id: current_user.id, revoked_at: nil).update_all(revoked_at: Time.current)
      end
      redirect_to mcp_connections_path, notice: "MCP 接続を解除しました。", status: :see_other
    end
  end
end
