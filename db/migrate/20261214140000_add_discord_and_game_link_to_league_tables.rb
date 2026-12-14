# frozen_string_literal: true

# Where a league table's message lives in Discord (module discord, 2026-12-14), and the online game's link the
# players use (made by Convoke, or pasted with /link).
class AddDiscordAndGameLinkToLeagueTables < ActiveRecord::Migration[8.1]
  def change
    change_table :league_tables, bulk: true do |t|
      t.string :discord_message_id
      t.string :discord_channel_id
      t.string :game_url
      t.string :game_password
      t.string :game_link_source
    end
  end
end
