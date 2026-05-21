# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_05_20_210005) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"
  enable_extension "pgcrypto"

  create_table "aiva_sessions", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.datetime "created_at", null: false
    t.text "encrypted_lms_token"
    t.text "encrypted_lms_token_iv"
    t.datetime "expires_at", null: false
    t.boolean "is_admin", default: false, null: false
    t.bigint "lms_tenant_id", null: false
    t.string "lms_user_id", limit: 255, null: false
    t.jsonb "user_metadata", default: {}
    t.index ["expires_at"], name: "index_aiva_sessions_on_expires_at"
    t.index ["lms_tenant_id", "lms_user_id"], name: "index_aiva_sessions_on_lms_tenant_id_and_lms_user_id"
  end

  create_table "conversations", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.jsonb "built_json", default: {}
    t.datetime "created_at", null: false
    t.datetime "expires_at"
    t.bigint "lms_tenant_id", null: false
    t.string "lms_user_id", limit: 255, null: false
    t.string "mode", limit: 20, null: false
    t.string "status", limit: 20, default: "in_progress", null: false
    t.jsonb "submission_response"
    t.datetime "updated_at", null: false
    t.index ["built_json"], name: "index_conversations_on_built_json", using: :gin
    t.index ["expires_at"], name: "index_conversations_on_expires_at_not_null", where: "(expires_at IS NOT NULL)"
    t.index ["lms_tenant_id"], name: "index_conversations_on_lms_tenant_id"
    t.index ["lms_user_id"], name: "index_conversations_on_lms_user_id"
    t.check_constraint "mode::text = ANY (ARRAY['chat'::character varying, 'upload'::character varying]::text[])", name: "conversations_mode_check"
    t.check_constraint "status::text = ANY (ARRAY['in_progress'::character varying, 'completed'::character varying, 'submitted'::character varying, 'failed'::character varying]::text[])", name: "conversations_status_check"
  end

  create_table "lms_tenants", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "display_name", limit: 255, null: false
    t.text "encrypted_oauth_client_secret"
    t.text "encrypted_oauth_client_secret_iv"
    t.string "host", limit: 255, null: false
    t.string "ingestion_endpoint", limit: 255, default: "/api/v1/admin/setup/ingest", null: false
    t.string "introspect_path", limit: 255, default: "/oauth/introspect", null: false
    t.string "oauth_client_id", limit: 255
    t.integer "retention_conversations_days"
    t.integer "retention_sessions_days"
    t.integer "retention_uploads_days"
    t.datetime "updated_at", null: false
    t.index ["host"], name: "index_lms_tenants_on_host_unique", unique: true
  end

  create_table "messages", force: :cascade do |t|
    t.text "content", null: false
    t.uuid "conversation_id", null: false
    t.datetime "created_at", null: false
    t.string "role", limit: 20, null: false
    t.index ["conversation_id", "created_at"], name: "index_messages_on_conversation_id_and_created_at"
    t.check_constraint "role::text = ANY (ARRAY['user'::character varying, 'assistant'::character varying, 'system'::character varying]::text[])", name: "messages_role_check"
  end

  create_table "uploaded_files", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "content_type", limit: 100, null: false
    t.uuid "conversation_id", null: false
    t.datetime "created_at", null: false
    t.datetime "expires_at"
    t.bigint "file_size", null: false
    t.string "original_filename", limit: 500, null: false
    t.boolean "processed", default: false, null: false
    t.text "storage_path", null: false
    t.index ["conversation_id"], name: "index_uploaded_files_on_conversation_id"
    t.index ["expires_at"], name: "index_uploaded_files_on_expires_at_not_null", where: "(expires_at IS NOT NULL)"
  end

  add_foreign_key "aiva_sessions", "lms_tenants"
  add_foreign_key "conversations", "lms_tenants"
  add_foreign_key "messages", "conversations", on_delete: :cascade
  add_foreign_key "uploaded_files", "conversations", on_delete: :cascade
end
