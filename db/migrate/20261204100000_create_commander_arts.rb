# frozen_string_literal: true

# Card art for the commanders players type on their entries (profile "Most played commanders"). One row per
# typed name (squished, downcased), filled from Scryfall by Commanders::LookupArtJob; empty art_urls = not found.
class CreateCommanderArts < ActiveRecord::Migration[8.1]
  def change
    create_table :commander_arts, id: :uuid do |t|
      t.string :name_key, null: false
      t.string :card_names, array: true, default: [], null: false
      t.string :art_urls, array: true, default: [], null: false
      t.string :artists, array: true, default: [], null: false
      t.datetime :looked_up_at, null: false
      t.timestamps
    end
    add_index :commander_arts, :name_key, unique: true
  end
end
