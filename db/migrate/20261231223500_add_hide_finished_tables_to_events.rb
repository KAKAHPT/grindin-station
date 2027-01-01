# frozen_string_literal: true

# Whether a tournament's round page and its TV screen leave out the tables that have finished.
class AddHideFinishedTablesToEvents < ActiveRecord::Migration[8.1]
  def change
    add_column :events, :hide_finished_tables, :boolean, default: false, null: false
  end
end
