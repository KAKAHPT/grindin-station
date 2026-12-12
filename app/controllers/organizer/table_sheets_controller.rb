# frozen_string_literal: true

module Organizer
  # A table's sheet in the Judge Center (2026-12-12): its players and every note written at that table, with a box to
  # write a note about the table. Only the event's organizers and judges, in the modal frame.
  class TableSheetsController < OrganizerController
    include JudgeTools

    layout :modal_layout
    allow_roles :organizer, :judge

    def show
      event = staffed_event
      load_table(event, event.pods.find(params.expect(:id)))
    end
  end
end
