class CreateMessages < ActiveRecord::Migration[8.1]
  def change
    create_table :messages do |t|
      t.uuid :conversation_id, null: false
      t.string :role, limit: 20, null: false
      t.text :content, null: false
      t.datetime :created_at, null: false

      t.check_constraint "role IN ('user','assistant','system')", name: "messages_role_check"
    end

    add_foreign_key :messages, :conversations, on_delete: :cascade
    add_index :messages, [ :conversation_id, :created_at ]
  end
end
