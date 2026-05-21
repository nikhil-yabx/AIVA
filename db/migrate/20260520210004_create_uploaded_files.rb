class CreateUploadedFiles < ActiveRecord::Migration[8.1]
  def change
    create_table :uploaded_files, id: :uuid, default: -> { "gen_random_uuid()" } do |t|
      t.uuid :conversation_id, null: false
      t.string :original_filename, limit: 500, null: false
      t.string :content_type, limit: 100, null: false
      t.bigint :file_size, null: false
      t.text :storage_path, null: false
      t.boolean :processed, null: false, default: false
      t.datetime :expires_at
      t.datetime :created_at, null: false
    end

    add_foreign_key :uploaded_files, :conversations, on_delete: :cascade
    add_index :uploaded_files, :conversation_id
    add_index :uploaded_files, :expires_at, where: "expires_at IS NOT NULL", name: "index_uploaded_files_on_expires_at_not_null"
  end
end
