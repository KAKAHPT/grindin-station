# frozen_string_literal: true

module Organizer
  # Everything the Judge Center recorded in an event, on one page to print or keep: infractions, judge calls, round
  # times, deck checks and notes. Only the event's organizers and judges, and only once the event is over.
  class InfractionDocumentsController < OrganizerController
    layout "print"
    allow_roles :organizer, :judge

    def show
      @event = staffed_event
      return redirect_to helpers.judge_center_path_for(@event) unless @event.finished?

      @document = JudgeCalls::Document.new(@event)
      Audit.record("data_exported", event: @event, kind: "infractions")
    end
  end
end
