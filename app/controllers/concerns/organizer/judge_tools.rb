# frozen_string_literal: true

module Organizer
  # What the Judge Center tools' pages share (2026-12-12): finding a player or a table inside the event, and loading
  # a player's or a table's sheet.
  module JudgeTools
    SHEET_TABS = %w[notes checks penalties].freeze

    private

    # The record with that id among the event's, nil for a blank id, 404 for an id of another event.
    def find_in(scope, id)
      scope.find(id) if id.present?
    end

    def load_sheet(event, participant, pod: find_in(event.pods, params[:pod_id]), note: JudgeNote.new)
      @event = event
      @participant = participant
      @pod = pod
      @note = note
      @tab = SHEET_TABS.include?(params[:tab]) ? params[:tab] : "notes"
    end

    def load_table(event, pod, note: JudgeNote.new)
      @event = event
      @pod = pod
      @note = note
    end
  end
end
