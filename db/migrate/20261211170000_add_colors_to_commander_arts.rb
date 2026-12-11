# frozen_string_literal: true

# The site's Metagame page shows each commander's colours (owner, 2026-12-11): the colour identity Scryfall gives,
# partners together, in W U B R G order. Null = not looked up yet (arts kept before this are looked up once more).
class AddColorsToCommanderArts < ActiveRecord::Migration[8.1]
  def change
    add_column :commander_arts, :colors, :string, array: true
  end
end
