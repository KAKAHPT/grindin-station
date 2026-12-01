# frozen_string_literal: true

# The organizer's own name ("Coimbra Cup"); blank keeps the person's name (EventOrganizer#name).
class AddNameToEventOrganizers < ActiveRecord::Migration[8.1]
  def change
    add_column :event_organizers, :name, :string
  end
end
