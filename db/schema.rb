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

ActiveRecord::Schema[8.1].define(version: 2026_12_28_120000) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"

  create_table "consultations", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.integer "status", default: 0, null: false
    t.datetime "ended_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id"], name: "index_consultations_on_user_id"
    t.index ["user_id"], name: "index_consultations_one_in_progress_per_user", unique: true, where: "(status = 0)"
    t.check_constraint "status = 0 AND ended_at IS NULL OR status = 1 AND ended_at IS NOT NULL", name: "consultations_status_matches_ended_at"
  end

  create_table "hypotheses", force: :cascade do |t|
    t.bigint "consultation_id", null: false
    t.text "content", null: false
    t.integer "feedback", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["consultation_id"], name: "index_hypotheses_on_consultation_id"
    t.check_constraint "feedback = ANY (ARRAY[0, 1, 2, 3])", name: "check_hypotheses_feedback"
  end

  create_table "users", force: :cascade do |t|
    t.string "email", null: false
    t.string "encrypted_password", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["email"], name: "index_users_on_email", unique: true
  end

  add_foreign_key "consultations", "users"
  add_foreign_key "hypotheses", "consultations"
end
