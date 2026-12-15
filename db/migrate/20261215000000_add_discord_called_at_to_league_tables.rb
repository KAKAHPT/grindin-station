# frozen_string_literal: true

# When the bot called a full table's four players in Discord (a new message: mentions added by editing the table's
# message ping nobody), so they are called once.
class AddDiscordCalledAtToLeagueTables < ActiveRecord::Migration[8.1]
  def change
    add_column :league_tables, :discord_called_at, :datetime
  end
end
