class CreateAivaSessions < ActiveRecord::Migration[8.1]
  def change
    create_table :aiva_sessions, id: :uuid, default: -> { "gen_random_uuid()" } do |t|
      t.bigint :lms_tenant_id, null: false
      t.string :lms_user_id, limit: 255, null: false
      t.text :encrypted_lms_token
      t.text :encrypted_lms_token_iv
      t.jsonb :user_metadata, default: {}
      t.boolean :is_admin, null: false, default: false
      t.datetime :expires_at, null: false
      t.datetime :created_at, null: false
    end

    add_foreign_key :aiva_sessions, :lms_tenants
    add_index :aiva_sessions, [ :lms_tenant_id, :lms_user_id ]
    add_index :aiva_sessions, :expires_at
  end
end
