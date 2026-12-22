# frozen_string_literal: true

# left_waitlist: a player removed while on the waiting list, so undoing the removal puts them back on it.
# added_by_organizer: picked by name by the organizer (the player did not sign up nor give their e-mail).
class AddOriginToEventParticipants < ActiveRecord::Migration[8.1]
  def change
    add_column :event_participants, :left_waitlist, :boolean, default: false, null: false
    add_column :event_participants, :added_by_organizer, :boolean, default: false, null: false
  end
end
