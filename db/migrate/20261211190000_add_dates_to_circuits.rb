# frozen_string_literal: true

# The organizer says when a circuit starts and ends (owner, 2026-12-11); its cards read the season from them.
class AddDatesToCircuits < ActiveRecord::Migration[8.1]
  def change
    add_column :circuits, :starts_on, :date
    add_column :circuits, :ends_on, :date
  end
end
