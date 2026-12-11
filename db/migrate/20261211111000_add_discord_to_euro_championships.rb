# frozen_string_literal: true

# The championship's own Discord, shown on top of its public page (owner, 2026-12-11).
class AddDiscordToEuroChampionships < ActiveRecord::Migration[8.1]
  def change
    add_column :euro_championships, :discord_url, :string
  end
end
