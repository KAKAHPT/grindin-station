# frozen_string_literal: true

# My decks (Moxfield decks, 2026-12-09): one row per player and Moxfield deck; `data` holds the snapshot the import
# brought over (commanders, colours, cards grouped by type, Moxfield's own update time).
class CreateDecks < ActiveRecord::Migration[8.1]
  def change # rubocop:disable Metrics/MethodLength -- one table
    create_table :decks, id: :uuid do |t|
      t.references :user, type: :uuid, null: false, foreign_key: { on_delete: :cascade }
      t.string :moxfield_id, null: false
      t.string :name
      t.string :state, null: false, default: "importing"
      t.string :failure
      t.jsonb :data, null: false, default: {}
      t.datetime :imported_at
      t.datetime :refreshed_at
      t.timestamps
    end
    add_index :decks, %i[user_id moxfield_id], unique: true
  end
end
