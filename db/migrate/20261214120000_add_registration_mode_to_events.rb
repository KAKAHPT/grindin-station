# frozen_string_literal: true

# Where a league's players register (2026-12-14): "site" (Register on the league page, as before) or "discord"
# (players type /register in the league's Discord channel; the site shows no Register).
class AddRegistrationModeToEvents < ActiveRecord::Migration[8.1]
  def change
    add_column :events, :registration_mode, :string, null: false, default: "site"
  end
end
