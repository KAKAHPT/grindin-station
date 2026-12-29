# frozen_string_literal: true

# Circuits a person saves (My events, Saved), and the circuit whose savers already heard of an event. The events in a
# circuit today are marked as told: only what comes in from now on is news.
class CreateSavedCircuits < ActiveRecord::Migration[8.1]
  def up
    create_table :saved_circuits, id: :uuid do |t|
      t.references :user, type: :uuid, null: false, foreign_key: true, index: false
      t.references :circuit, type: :uuid, null: false, foreign_key: true
      t.timestamps
      t.index %i[user_id circuit_id], unique: true
    end
    add_column :events, :circuit_told_id, :uuid
    execute "UPDATE events SET circuit_told_id = circuit_id WHERE circuit_id IS NOT NULL AND state <> 0"
  end

  def down
    remove_column :events, :circuit_told_id
    drop_table :saved_circuits
  end
end
