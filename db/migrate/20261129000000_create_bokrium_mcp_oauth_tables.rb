class CreateBokriumMcpOauthTables < ActiveRecord::Migration[8.1]
  def change
    create_table :oauth_applications do |t|
      t.string :name, null: false
      t.string :uid, null: false
      t.string :secret
      t.text :redirect_uri, null: false
      t.string :scopes, null: false, default: ""
      t.boolean :confidential, null: false, default: false
      t.timestamps
      t.index :uid, unique: true
    end

    create_table :oauth_access_grants do |t|
      t.references :resource_owner, null: false, foreign_key: { to_table: :users, on_delete: :cascade }
      t.references :application, null: false, foreign_key: { to_table: :oauth_applications, on_delete: :cascade }
      t.string :token, null: false
      t.integer :expires_in, null: false
      t.text :redirect_uri, null: false
      t.string :scopes, null: false, default: ""
      t.string :code_challenge, null: false
      t.string :code_challenge_method, null: false
      t.string :resource, null: false
      t.datetime :created_at, null: false
      t.datetime :revoked_at
      t.index :token, unique: true
    end

    create_table :oauth_access_tokens do |t|
      t.references :resource_owner, null: false, foreign_key: { to_table: :users, on_delete: :cascade }
      t.references :application, null: false, foreign_key: { to_table: :oauth_applications, on_delete: :cascade }
      t.string :token, null: false
      t.string :refresh_token
      t.integer :expires_in, null: false
      t.string :scopes, null: false, default: ""
      t.string :resource, null: false
      t.datetime :created_at, null: false
      t.datetime :revoked_at
      t.index :token, unique: true
      t.index :refresh_token, unique: true
    end
  end
end
