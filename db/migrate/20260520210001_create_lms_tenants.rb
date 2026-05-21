class CreateLmsTenants < ActiveRecord::Migration[8.1]
  def change
    enable_extension "pgcrypto" unless extension_enabled?("pgcrypto")

    create_table :lms_tenants do |t|
      t.string :host, limit: 255, null: false
      t.string :display_name, limit: 255, null: false
      t.string :oauth_client_id, limit: 255
      t.text :encrypted_oauth_client_secret
      t.text :encrypted_oauth_client_secret_iv
      t.string :introspect_path, limit: 255, null: false, default: "/oauth/introspect"
      t.string :ingestion_endpoint, limit: 255, null: false, default: "/api/v1/admin/setup/ingest"
      t.integer :retention_conversations_days
      t.integer :retention_uploads_days
      t.integer :retention_sessions_days

      t.timestamps
    end

    add_index :lms_tenants, :host, unique: true, name: "index_lms_tenants_on_host_unique"
  end
end
