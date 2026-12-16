# frozen_string_literal: true

# A site admin can leave a tournament out of the site's Metagame page and circuits' Metagame tabs (owner, 2026-12-16).
class AddMetagameExcludedToEvents < ActiveRecord::Migration[8.1]
  def change
    add_column :events, :metagame_excluded, :boolean, default: false, null: false
  end
end
