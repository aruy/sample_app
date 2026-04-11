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

ActiveRecord::Schema[8.1].define(version: 2026_04_11_040000) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"

  create_table "auth_audit_logs", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "detail"
    t.string "endpoint", null: false
    t.string "ip_address", null: false
    t.string "outcome", null: false
    t.integer "status_code", null: false
    t.datetime "updated_at", null: false
    t.string "username"
    t.index ["created_at"], name: "index_auth_audit_logs_on_created_at"
    t.index ["endpoint", "created_at"], name: "index_auth_audit_logs_on_endpoint_and_created_at"
    t.index ["endpoint"], name: "index_auth_audit_logs_on_endpoint"
    t.index ["ip_address"], name: "index_auth_audit_logs_on_ip_address"
    t.index ["username"], name: "index_auth_audit_logs_on_username"
  end

  create_table "users", force: :cascade do |t|
    t.boolean "active", default: true, null: false
    t.datetime "created_at", null: false
    t.integer "failed_auth_attempts_count", default: 0, null: false
    t.datetime "last_auth_success_at"
    t.datetime "last_failed_auth_at"
    t.integer "last_otp_timestamp", default: 0, null: false
    t.datetime "totp_registered_at"
    t.string "totp_secret", null: false
    t.datetime "updated_at", null: false
    t.string "username", null: false
    t.index ["username"], name: "index_users_on_username", unique: true
  end
end
