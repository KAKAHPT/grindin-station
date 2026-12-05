# frozen_string_literal: true

# A league may accept tables of three (owner, 2026-12-05): the opener starts the table at three players.
class AddPodsOfThreeToEvents < ActiveRecord::Migration[8.1]
  def change
    add_column :events, :pods_of_three, :boolean, default: false, null: false
  end
end
