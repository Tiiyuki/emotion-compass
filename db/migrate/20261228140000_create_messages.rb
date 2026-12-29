class CreateMessages < ActiveRecord::Migration[8.1]
  def change
    create_table :messages do |t|
      t.references :consultation, null: false, foreign_key: true
      t.references :hypothesis, null: true, foreign_key: true
      t.references :coping_proposal, null: true, foreign_key: true
      t.integer :role, null: false
      t.text :content, null: false
      t.integer :input_type
      t.integer :message_type, null: false
      t.jsonb :choices
      t.timestamps null: false

      t.check_constraint "role IN (0, 1)", name: "check_messages_role"
      t.check_constraint "input_type IS NULL OR input_type IN (0, 1)", name: "check_messages_input_type"
      t.check_constraint "message_type IN (0, 1, 2, 3, 4, 5, 6, 7)", name: "check_messages_message_type"
      t.check_constraint "(role = 0 AND input_type IS NOT NULL) OR (role = 1 AND input_type IS NULL)", name: "check_messages_role_input_type"
      t.check_constraint "(role = 0 AND message_type IN (1, 3, 4, 7)) OR (role = 1 AND message_type IN (0, 2, 5, 6))", name: "check_messages_role_message_type"
      t.check_constraint "hypothesis_id IS NULL OR coping_proposal_id IS NULL", name: "check_messages_hypothesis_or_proposal"
      t.check_constraint "message_type NOT IN (2, 3) OR hypothesis_id IS NOT NULL", name: "check_messages_required_hypothesis"
      t.check_constraint "message_type NOT IN (6, 7) OR coping_proposal_id IS NOT NULL", name: "check_messages_required_coping_proposal"
      t.check_constraint "CASE WHEN choices IS NULL THEN TRUE WHEN jsonb_typeof(choices) = 'array' THEN jsonb_array_length(choices) BETWEEN 2 AND 4 ELSE FALSE END", name: "check_messages_choices_count"
      t.check_constraint "choices IS NULL OR (jsonb_typeof(choices) = 'array' AND NOT jsonb_path_exists(choices, 'strict $[*] ? (@.type() != \"string\")', '{}'::jsonb, true))", name: "check_messages_choices_elements"
      t.check_constraint "choices IS NULL OR NOT (choices @> '[\"\"]'::jsonb)", name: "check_messages_choices_no_empty_string"
      t.check_constraint "choices IS NULL OR message_type = 0", name: "check_messages_message_type_choices"
      t.check_constraint "content <> ''", name: "check_messages_content_not_empty"

      t.index [ :consultation_id, :created_at, :id ], name: "index_messages_on_consultation_history"
      t.index :hypothesis_id, unique: true, where: "message_type = 2", name: "unique_hypothesis_message"
    end
  end
end
