# frozen_string_literal: true

# An organizer may hide from the organizers list (owner, 2026-12-11); listed unless they say so.
class AddListedToEventOrganizers < ActiveRecord::Migration[8.1]
  def change
    add_column :event_organizers, :listed, :boolean, null: false, default: true
  end
end
