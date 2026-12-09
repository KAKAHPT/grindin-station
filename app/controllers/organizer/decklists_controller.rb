# frozen_string_literal: true

module Organizer
  # The copy of a deck a player registered with (Moxfield decks, 2026-12-09), for the event's staff during the event:
  # the list grouped by type, with the Moxfield link as a second choice. Opened from the roster and the Judge Center.
  class DecklistsController < OrganizerController
    layout :modal_layout
    allow_roles :organizer, :judge, :scorekeeper

    def show
      @event = staffed_event
      @participant = @event.event_participants.find(params.expect(:id))
    end
  end
end
