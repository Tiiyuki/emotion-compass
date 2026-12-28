# frozen_string_literal: true

class CreateHypotheses < ActiveRecord::Migration[8.1]
  def change
    create_table :hypotheses do |t|
      t.references :consultation, null: false, foreign_key: true
      t.text :content, null: false
      t.integer :feedback, null: false, default: 0

      t.timestamps null: false
    end

    add_check_constraint :hypotheses, "feedback IN (0, 1, 2, 3)", name: "check_hypotheses_feedback"
  end
end
