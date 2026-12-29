class CreateCopingProposalsAndSuggestions < ActiveRecord::Migration[8.1]
  def change
    create_table :coping_proposals do |t|
      t.references :hypothesis, null: false, foreign_key: true
      t.integer :response, null: false, default: 0
      t.timestamps null: false
      t.check_constraint "response IN (0, 1, 2, 3, 4)", name: "check_coping_proposals_response"
      t.index :hypothesis_id, unique: true, where: "response = 0", name: "unique_pending_coping_proposal"
    end

    create_table :coping_suggestions do |t|
      t.references :coping_proposal, null: false, foreign_key: true
      t.string :title, null: false
      t.text :content, null: false
      t.integer :category, null: false
      t.boolean :selected, null: false, default: false
      t.timestamps null: false
      t.check_constraint "category IN (0, 1)", name: "check_coping_suggestions_category"
      t.index :coping_proposal_id, unique: true, where: "selected = true", name: "unique_selected_coping_suggestion"
    end
  end
end
