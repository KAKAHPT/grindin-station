# frozen_string_literal: true

# The organizer can offer a waiting player a place: "sent" until the player answers, "declined" when they say no;
# accepting takes the place (EventParticipant#promote!) and clears it.
class AddWaitlistInviteToEventParticipants < ActiveRecord::Migration[8.1]
  def change
    add_column :event_participants, :waitlist_invite, :string
  end
end
