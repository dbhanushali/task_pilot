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

ActiveRecord::Schema[8.1].define(version: 2026_12_20_130000) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"

  create_table "memberships", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.bigint "organization_id", null: false
    t.string "role", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["organization_id"], name: "index_memberships_on_organization_id"
    t.index ["user_id", "organization_id"], name: "index_memberships_on_user_id_and_organization_id", unique: true
    t.check_constraint "role::text = 'owner'::text OR role::text = 'member'::text", name: "memberships_role_known"
  end

  create_table "organizations", force: :cascade do |t|
    t.string "name", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.check_constraint "char_length(name::text) >= 1 AND char_length(name::text) <= 100 AND name::text ~ '[^[:space:]]'::text", name: "organizations_name_length"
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
    t.index ["available_at"], name: "index_registration_deliveries_ready", where: "((delivered_at IS NULL) AND (revoked_at IS NULL))"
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
    t.index ["current"], name: "index_registration_policy_publications_current", unique: true, where: "current"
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
    t.index ["expires_at"], name: "index_sessions_on_expires_at"
    t.index ["token_digest"], name: "index_sessions_on_token_digest", unique: true
    t.index ["user_id", "revoked_at"], name: "index_sessions_on_user_id_and_revoked_at"
    t.index ["user_id"], name: "index_sessions_on_user_id"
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
    t.index "lower(regexp_replace((email)::text, '^[[:space:]]+|[[:space:]]+$'::text, ''::text, 'g'::text))", name: "index_users_on_canonical_email", unique: true
    t.index ["confirmation_token"], name: "index_users_on_confirmation_token", unique: true, where: "(confirmation_token IS NOT NULL)"
    t.index ["reset_password_token"], name: "index_users_on_reset_password_token", unique: true
    t.check_constraint "char_length(lower(regexp_replace(email::text, '^[[:space:]]+|[[:space:]]+$'::text, ''::text, 'g'::text))) >= 3 AND char_length(lower(regexp_replace(email::text, '^[[:space:]]+|[[:space:]]+$'::text, ''::text, 'g'::text))) <= 254", name: "users_email_length"
    t.check_constraint "char_length(name::text) >= 1 AND char_length(name::text) <= 100 AND name::text ~ '[^[:space:]]'::text", name: "users_name_length"
  end

  add_foreign_key "memberships", "organizations", on_delete: :restrict
  add_foreign_key "memberships", "users", on_delete: :restrict
  add_foreign_key "registration_deliveries", "users", on_delete: :restrict
  add_foreign_key "registration_policy_acceptances", "registration_policy_publications", on_delete: :restrict
  add_foreign_key "registration_policy_acceptances", "users", on_delete: :restrict
  add_foreign_key "sessions", "users"
end
