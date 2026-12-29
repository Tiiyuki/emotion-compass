class CreateConfirmedFacts < ActiveRecord::Migration[8.1]
  def change
    create_table :confirmed_facts do |t|
      t.text :content, null: false
      t.references :message, null: false, foreign_key: true

      t.timestamps null: false
    end
  end
end
