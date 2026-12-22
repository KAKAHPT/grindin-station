# frozen_string_literal: true

# How an event names its players (owner, 2026-12-22): name | discord | both; and when Grindin last asked Discord for a
# linked account's current username.
class AddPlayerNamesToEvents < ActiveRecord::Migration[8.1]
  def change
    add_column :events, :player_names, :string, null: false, default: "name"
    add_column :identities, :name_checked_at, :datetime
  end
end
