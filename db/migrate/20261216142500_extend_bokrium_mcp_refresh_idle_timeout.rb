class ExtendBokriumMcpRefreshIdleTimeout < ActiveRecord::Migration[8.1]
  def change
    # Keep the original deadline for issued tokens, including idle-expired ones.
    add_column :oauth_access_tokens, :mcp_refresh_idle_days, :integer, default: 30, null: false
    change_column_default :oauth_access_tokens, :mcp_refresh_idle_days, from: 30, to: 90
  end
end
