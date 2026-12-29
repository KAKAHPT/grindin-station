# frozen_string_literal: true

# A judge's choice of what their public profile opens on: the judge view, or the player's (the default).
class AddJudgeFirstToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :judge_first, :boolean, default: false, null: false
  end
end
