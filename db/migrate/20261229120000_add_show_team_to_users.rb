# frozen_string_literal: true

# Whether a player's team stands beside their name in the lists of an event (User#team_beside_name).
class AddShowTeamToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :show_team, :boolean, null: false, default: true
  end
end
