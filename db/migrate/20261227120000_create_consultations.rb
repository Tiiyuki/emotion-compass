# frozen_string_literal: true

class CreateConsultations < ActiveRecord::Migration[8.1]
  def change
    create_table :consultations do |t|
      t.references :user, null: false, foreign_key: true
      t.integer :status, null: false, default: 0
      t.datetime :ended_at

      t.timestamps null: false
    end

    add_index :consultations, :user_id,
              unique: true,
              where: "status = 0",
              name: "index_consultations_one_in_progress_per_user"

    add_check_constraint :consultations,
                         "(status = 0 AND ended_at IS NULL) OR (status = 1 AND ended_at IS NOT NULL)",
                         name: "consultations_status_matches_ended_at"
  end
end
