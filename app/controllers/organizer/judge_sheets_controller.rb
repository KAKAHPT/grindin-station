# frozen_string_literal: true

module Organizer
  # A player's sheet in the Judge Center (2026-12-12): the notes the staff wrote about them, their deck checks and
  # their penalties in this event, with a box to write a note. Only the event's organizers and judges; opened in the
  # modal frame from a seat's ⋯ menu (pod_id: the table they sit at, for the note's round and table).
  class JudgeSheetsController < OrganizerController
    include JudgeTools

    layout :modal_layout
    allow_roles :organizer, :judge

    def show
      event = staffed_event
      load_sheet(event, event.event_participants.find(params.expect(:id)))
    end
  end
end
