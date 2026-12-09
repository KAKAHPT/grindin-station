# frozen_string_literal: true

# Moxfield decks (2026-12-09): a registration keeps a frozen copy of the deck it was confirmed with; a player chooses
# whether their decklists go public when an event ends; events finished before this keep the organizer's old switch
# (show_decklists) as the rule, newer ones follow each player's choice.
class AddDeckCopyAndDecklistRule < ActiveRecord::Migration[8.1]
  def change
    add_column :event_participants, :deck_snapshot, :jsonb
    add_column :event_participants, :deck_snapshot_at, :datetime
    add_reference :event_participants, :deck, type: :uuid, foreign_key: { on_delete: :nullify }
    add_column :users, :share_decklists, :boolean, null: false, default: true
    add_column :events, :decklist_rule, :string, null: false, default: "player"

    reversible do |dir|
      # 5 = finished for both Tournament and League (integer enums).
      dir.up { execute "UPDATE events SET decklist_rule = 'organizer' WHERE state = 5" }
    end
  end
end
