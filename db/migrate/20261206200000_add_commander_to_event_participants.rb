# frozen_string_literal: true

# The decklist is a Moxfield link only (owner, 2026-12-06), so the commander shown on profiles and standings gets its
# own optional field: typed by the player beside the link, or filled in by the staff.
class AddCommanderToEventParticipants < ActiveRecord::Migration[8.1]
  def change
    add_column :event_participants, :commander, :string, limit: 120
  end
end
