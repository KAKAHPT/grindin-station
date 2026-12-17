# frozen_string_literal: true

# A circuit may end in a final tournament (owner, 2026-12-17): how it ends, the final and its number of places; the
# players the organizer took out of the final's list; an invited player's "I can't go".
class AddCircuitFinal < ActiveRecord::Migration[8.1]
  def change # rubocop:disable Metrics/MethodLength -- one line per column
    change_table :circuits, bulk: true do |t|
      t.string :ending, default: "standings", null: false
      t.uuid :final_event_id
      t.integer :final_spots
      t.index :final_event_id, unique: true
    end
    add_foreign_key :circuits, :events, column: :final_event_id, on_delete: :nullify

    create_table :circuit_final_removals, id: :uuid do |t|
      t.references :circuit, type: :uuid, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :player, type: :uuid, null: false, foreign_key: { on_delete: :cascade }
      t.references :removed_by, type: :uuid, foreign_key: { to_table: :users, on_delete: :nullify }
      t.timestamps
      t.index %i[circuit_id player_id], unique: true
    end

    add_column :event_invitations, :declined_at, :datetime
  end
end
