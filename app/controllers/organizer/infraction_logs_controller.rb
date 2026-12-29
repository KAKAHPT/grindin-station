# frozen_string_literal: true

module Organizer
  # What the Judge Center recorded, in a window over it: one round's infractions, judge calls, notes and deck checks
  # (?round=N), or the infractions of every round (all=1). Only the event's organizers and judges.
  class InfractionLogsController < OrganizerController
    layout :modal_layout
    allow_roles :organizer, :judge

    def show
      @event = staffed_event
      @round = @event.rounds.published.find_by(number: params[:round].to_s[/\A\d{1,4}\z/])
      @all = params[:all].present? || @round.nil?
      @log = JudgeCalls::Document.new(@event)
    end
  end
end
