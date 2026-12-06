# frozen_string_literal: true

# The official list of cards that can be a commander (from Scryfall, refreshed daily): players pick their commander
# from it instead of typing free text, so a name is always a real card (owner, 2026-12-06).
class CreateCommanderCards < ActiveRecord::Migration[8.1]
  def change
    create_table :commander_cards, id: :uuid do |t|
      t.string :name, null: false
      t.string :name_key, null: false
      t.timestamps
    end
    add_index :commander_cards, :name_key, unique: true, opclass: :varchar_pattern_ops
  end
end
