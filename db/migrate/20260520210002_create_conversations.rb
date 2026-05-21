class CreateConversations < ActiveRecord::Migration[8.1]
  def change
    create_table :conversations, id: :uuid, default: -> { "gen_random_uuid()" } do |t|
      t.bigint :lms_tenant_id, null: false
      t.string :lms_user_id, limit: 255, null: false
      t.string :mode, limit: 20, null: false
      t.string :status, limit: 20, null: false, default: "in_progress"
      t.jsonb :built_json, default: {}
      t.jsonb :submission_response
      t.datetime :expires_at

      t.timestamps

      t.check_constraint "mode IN ('chat','upload')", name: "conversations_mode_check"
      t.check_constraint "status IN ('in_progress','completed','submitted','failed')", name: "conversations_status_check"
    end

    add_foreign_key :conversations, :lms_tenants
    add_index :conversations, :lms_tenant_id
    add_index :conversations, :lms_user_id
    add_index :conversations, :expires_at, where: "expires_at IS NOT NULL", name: "index_conversations_on_expires_at_not_null"
    add_index :conversations, :built_json, using: :gin
  end
end
