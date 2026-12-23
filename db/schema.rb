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

ActiveRecord::Schema[8.1].define(version: 2026_12_23_160000) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"

  create_table "active_storage_attachments", force: :cascade do |t|
    t.string "name", null: false
    t.string "record_type", null: false
    t.bigint "record_id", null: false
    t.bigint "blob_id", null: false
    t.datetime "created_at", null: false
    t.index ["blob_id"], name: "index_active_storage_attachments_on_blob_id"
    t.index ["record_type", "record_id", "name", "blob_id"], name: "index_active_storage_attachments_uniqueness", unique: true
  end

  create_table "active_storage_blobs", force: :cascade do |t|
    t.string "key", null: false
    t.string "filename", null: false
    t.string "content_type"
    t.text "metadata"
    t.string "service_name", null: false
    t.bigint "byte_size", null: false
    t.string "checksum"
    t.datetime "created_at", null: false
    t.index ["key"], name: "index_active_storage_blobs_on_key", unique: true
  end

  create_table "active_storage_variant_records", force: :cascade do |t|
    t.bigint "blob_id", null: false
    t.string "variation_digest", null: false
    t.index ["blob_id", "variation_digest"], name: "index_active_storage_variant_records_uniqueness", unique: true
  end

  create_table "areas", force: :cascade do |t|
    t.bigint "organization_id", null: false
    t.string "name", null: false
    t.text "description"
    t.decimal "weight", precision: 8, scale: 2, default: "1.0", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "deleted_at"
    t.datetime "archived_at"
    t.bigint "merged_into_id"
    t.string "code", null: false
    t.string "color", limit: 20
    t.string "icon", limit: 50
    t.index ["archived_at"], name: "index_areas_on_archived_at"
    t.index ["deleted_at"], name: "index_areas_on_deleted_at"
    t.index ["merged_into_id"], name: "index_areas_on_merged_into_id"
    t.index ["organization_id"], name: "index_areas_on_organization_id"
    t.check_constraint "char_length(name::text) >= 1 AND char_length(name::text) <= 100 AND name::text ~ '[^[:space:]]'::text", name: "areas_name_length"
    t.check_constraint "color IS NULL OR color::text ~ '^#[0-9A-Fa-f]{6}$'::text", name: "areas_color_format"
    t.check_constraint "weight > 0::numeric", name: "areas_weight_positive"
  end

  create_table "audits", force: :cascade do |t|
    t.integer "auditable_id"
    t.string "auditable_type"
    t.integer "associated_id"
    t.string "associated_type"
    t.integer "user_id"
    t.string "user_type"
    t.string "username"
    t.string "action"
    t.text "audited_changes"
    t.integer "version", default: 0
    t.string "comment"
    t.string "remote_address"
    t.string "request_uuid"
    t.datetime "created_at"
    t.string "category"
    t.string "result"
    t.integer "target_user_id"
    t.string "user_agent"
    t.jsonb "metadata", default: {}
    t.datetime "expires_at"
    t.datetime "deleted_at"
    t.index ["associated_type", "associated_id"], name: "associated_index"
    t.index ["auditable_type", "auditable_id", "version"], name: "auditable_index"
    t.index ["created_at"], name: "index_audits_on_created_at"
    t.index ["expires_at"], name: "index_audits_on_expires_at"
    t.index ["request_uuid"], name: "index_audits_on_request_uuid"
    t.index ["target_user_id"], name: "index_audits_on_target_user_id"
    t.index ["user_id", "user_type"], name: "user_index"
  end

  create_table "memberships", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.bigint "organization_id", null: false
    t.string "role", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "deleted_at"
    t.index ["deleted_at"], name: "index_memberships_on_deleted_at"
    t.index ["organization_id"], name: "index_memberships_on_organization_id"
    t.index ["user_id", "organization_id"], name: "index_memberships_on_user_id_and_organization_id", unique: true
    t.check_constraint "role::text = 'owner'::text OR role::text = 'member'::text", name: "memberships_role_known"
  end

  create_table "organizations", force: :cascade do |t|
    t.string "name", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "deleted_at"
    t.index ["deleted_at"], name: "index_organizations_on_deleted_at"
    t.check_constraint "char_length(name::text) >= 1 AND char_length(name::text) <= 100 AND name::text ~ '[^[:space:]]'::text", name: "organizations_name_length"
  end

  create_table "permissions", force: :cascade do |t|
    t.string "name", null: false
    t.string "resource", null: false
    t.string "action", null: false
    t.text "description"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "deleted_at"
    t.index ["deleted_at"], name: "index_permissions_on_deleted_at"
    t.index ["name"], name: "index_permissions_on_name", unique: true
    t.index ["resource", "action"], name: "index_permissions_on_resource_and_action", unique: true
  end

  create_table "registration_deliveries", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "email", null: false
    t.string "kind", null: false
    t.string "nonce", null: false
    t.datetime "expires_at", null: false
    t.datetime "available_at", null: false
    t.datetime "delivered_at"
    t.datetime "revoked_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "deleted_at"
    t.index ["available_at"], name: "index_registration_deliveries_ready", where: "((delivered_at IS NULL) AND (revoked_at IS NULL))"
    t.index ["deleted_at"], name: "index_registration_deliveries_on_deleted_at"
    t.index ["nonce"], name: "index_registration_deliveries_on_nonce", unique: true
    t.index ["user_id"], name: "index_registration_deliveries_live_verification", unique: true, where: "(((kind)::text = 'verification'::text) AND (revoked_at IS NULL))"
    t.index ["user_id"], name: "index_registration_deliveries_on_user_id"
    t.index ["user_id"], name: "index_registration_deliveries_one_welcome", unique: true, where: "((kind)::text = 'welcome'::text)"
    t.check_constraint "kind::text = 'verification'::text OR kind::text = 'welcome'::text", name: "registration_deliveries_kind_known"
  end

  create_table "registration_policy_acceptances", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.bigint "registration_policy_publication_id", null: false
    t.string "kind", null: false
    t.string "document_version", null: false
    t.datetime "accepted_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "deleted_at"
    t.index ["deleted_at"], name: "index_registration_policy_acceptances_on_deleted_at"
    t.index ["registration_policy_publication_id"], name: "index_registration_policy_acceptances_publication"
    t.index ["user_id", "registration_policy_publication_id", "kind"], name: "index_registration_policy_acceptances_event", unique: true
    t.check_constraint "kind::text = 'terms'::text OR kind::text = 'privacy'::text", name: "registration_policy_acceptances_kind_known"
  end

  create_table "registration_policy_publications", force: :cascade do |t|
    t.string "terms_version", null: false
    t.text "terms_text", null: false
    t.string "privacy_version", null: false
    t.text "privacy_text", null: false
    t.datetime "approved_at", null: false
    t.boolean "current", default: false, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "withdrawn_at"
    t.datetime "deleted_at"
    t.index ["current"], name: "index_registration_policy_publications_current", unique: true, where: "current"
    t.index ["deleted_at"], name: "index_registration_policy_publications_on_deleted_at"
  end

  create_table "role_permissions", force: :cascade do |t|
    t.bigint "role_id", null: false
    t.bigint "permission_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "deleted_at"
    t.index ["deleted_at"], name: "index_role_permissions_on_deleted_at"
    t.index ["permission_id"], name: "index_role_permissions_on_permission_id"
    t.index ["role_id", "permission_id"], name: "index_role_permissions_on_role_id_and_permission_id", unique: true
    t.index ["role_id"], name: "index_role_permissions_on_role_id"
  end

  create_table "roles", force: :cascade do |t|
    t.string "name", null: false
    t.text "description"
    t.boolean "system", default: false, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "deleted_at"
    t.index ["deleted_at"], name: "index_roles_on_deleted_at"
    t.index ["name"], name: "index_roles_on_name", unique: true
  end

  create_table "sessions", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "token_digest", null: false
    t.string "user_agent"
    t.string "ip_address"
    t.datetime "created_at", default: -> { "CURRENT_TIMESTAMP" }, null: false
    t.datetime "last_activity_at", default: -> { "CURRENT_TIMESTAMP" }, null: false
    t.datetime "expires_at", null: false
    t.datetime "revoked_at"
    t.datetime "deleted_at"
    t.index ["deleted_at"], name: "index_sessions_on_deleted_at"
    t.index ["expires_at"], name: "index_sessions_on_expires_at"
    t.index ["token_digest"], name: "index_sessions_on_token_digest", unique: true
    t.index ["user_id", "revoked_at"], name: "index_sessions_on_user_id_and_revoked_at"
    t.index ["user_id"], name: "index_sessions_on_user_id"
  end

  create_table "user_roles", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.bigint "role_id", null: false
    t.string "scope_type"
    t.bigint "scope_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "deleted_at"
    t.index ["deleted_at"], name: "index_user_roles_on_deleted_at"
    t.index ["role_id"], name: "index_user_roles_on_role_id"
    t.index ["user_id", "role_id", "scope_type", "scope_id"], name: "index_user_roles_unique", unique: true
    t.index ["user_id"], name: "index_user_roles_on_user_id"
  end

  create_table "users", force: :cascade do |t|
    t.string "name", null: false
    t.string "email", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "encrypted_password"
    t.boolean "registration_pending", default: false, null: false
    t.datetime "confirmed_at"
    t.integer "registration_verification_failures", default: 0, null: false
    t.datetime "registration_verification_window_at"
    t.datetime "registration_retired_at"
    t.string "confirmation_token"
    t.datetime "confirmation_sent_at"
    t.datetime "remember_created_at"
    t.integer "failed_attempts", default: 0, null: false
    t.datetime "locked_at"
    t.integer "failed_login_attempts", default: 0, null: false
    t.datetime "locked_until"
    t.string "reset_password_token"
    t.datetime "reset_password_sent_at"
    t.datetime "deactivated_at"
    t.datetime "suspended_at"
    t.bigint "suspended_by_id"
    t.datetime "deletion_requested_at"
    t.datetime "deletion_scheduled_at"
    t.datetime "deletion_confirmed_at"
    t.datetime "deletion_cancelled_at"
    t.text "deletion_reason"
    t.datetime "deleted_at"
    t.string "slug"
    t.datetime "last_login_at"
    t.string "last_login_ip"
    t.string "last_login_user_agent"
    t.datetime "last_failed_login_at"
    t.bigint "current_organization_id"
    t.index "lower(regexp_replace((email)::text, '^[[:space:]]+|[[:space:]]+$'::text, ''::text, 'g'::text))", name: "index_users_on_canonical_email", unique: true
    t.index ["confirmation_token"], name: "index_users_on_confirmation_token", unique: true, where: "(confirmation_token IS NOT NULL)"
    t.index ["current_organization_id"], name: "index_users_on_current_organization_id"
    t.index ["deleted_at"], name: "index_users_on_deleted_at"
    t.index ["email"], name: "index_users_on_email_active", unique: true, where: "(deleted_at IS NULL)"
    t.index ["reset_password_token"], name: "index_users_on_reset_password_token", unique: true
    t.index ["slug"], name: "index_users_on_slug", unique: true
    t.index ["suspended_by_id"], name: "index_users_on_suspended_by_id"
    t.check_constraint "char_length(lower(regexp_replace(email::text, '^[[:space:]]+|[[:space:]]+$'::text, ''::text, 'g'::text))) >= 3 AND char_length(lower(regexp_replace(email::text, '^[[:space:]]+|[[:space:]]+$'::text, ''::text, 'g'::text))) <= 254", name: "users_email_length"
    t.check_constraint "char_length(name::text) >= 1 AND char_length(name::text) <= 100 AND name::text ~ '[^[:space:]]'::text", name: "users_name_length"
  end

  add_foreign_key "active_storage_attachments", "active_storage_blobs", column: "blob_id"
  add_foreign_key "active_storage_variant_records", "active_storage_blobs", column: "blob_id"
  add_foreign_key "areas", "areas", column: "merged_into_id", on_delete: :nullify
  add_foreign_key "areas", "organizations", on_delete: :restrict
  add_foreign_key "memberships", "organizations", on_delete: :restrict
  add_foreign_key "memberships", "users", on_delete: :restrict
  add_foreign_key "registration_deliveries", "users", on_delete: :restrict
  add_foreign_key "registration_policy_acceptances", "registration_policy_publications", on_delete: :restrict
  add_foreign_key "registration_policy_acceptances", "users", on_delete: :restrict
  add_foreign_key "role_permissions", "permissions", on_delete: :cascade
  add_foreign_key "role_permissions", "roles", on_delete: :cascade
  add_foreign_key "sessions", "users"
  add_foreign_key "user_roles", "roles", on_delete: :cascade
  add_foreign_key "user_roles", "users", on_delete: :cascade
end
