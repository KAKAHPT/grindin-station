# frozen_string_literal: true

# Pronouns from a fixed list, shown after the name in standings and tables (owner, 2026-12-12).
class AddPronounsToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :pronouns, :string
  end
end
