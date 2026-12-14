# frozen_string_literal: true

# A league's Discord server and channel for the Grindin bot (2026-12-14, module discord): one row per league,
# kept when disconnected (disconnected_at) and reused when the bot is added again.
class CreateLeagueDiscordLinks < ActiveRecord::Migration[8.1]
  def change # rubocop:disable Metrics/AbcSize, Metrics/MethodLength -- one table's columns
    create_table :league_discord_links, id: :uuid do |t|
      t.references :league, type: :uuid, null: false, index: { unique: true },
                            foreign_key: { to_table: :events, on_delete: :cascade }
      t.string :guild_id, null: false
      t.string :guild_name
      t.string :channel_id
      t.string :channel_name
      t.string :player_role_ids, array: true, null: false, default: []
      t.string :staff_role_id
      t.string :standings_post, null: false, default: "after_game"
      t.boolean :convoke, null: false, default: true
      t.string :language, null: false, default: "en"
      t.string :invite_url
      t.references :connected_by, type: :uuid, foreign_key: { to_table: :users, on_delete: :nullify }
      t.datetime :connected_at, null: false
      t.datetime :disconnected_at
      t.timestamps
    end
    # One league per channel among the links in use.
    add_index :league_discord_links, %i[guild_id channel_id],
              unique: true, where: "disconnected_at IS NULL AND channel_id IS NOT NULL",
              name: "index_league_discord_links_on_channel_in_use"
  end
end
