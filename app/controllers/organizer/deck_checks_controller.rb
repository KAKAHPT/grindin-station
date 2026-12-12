# frozen_string_literal: true

module Organizer
  # A deck check from the Judge Center (2026-12-12): the registered list (the frozen copy, else the link), a clock
  # from the moment the dialog opened, then All good (back to the player's sheet) or Problem found with what was
  # wrong (the penalty form opens filled in: Tournament Error, Deck Problem, the text).
  class DeckChecksController < OrganizerController
    include JudgeTools

    layout :modal_layout
    allow_roles :organizer, :judge

    def new
      @event = staffed_event
      @participant = @event.event_participants.find(params.expect(:participant_id))
      @pod = find_in(@event.pods, params[:pod_id])
      @check = DeckCheck.new(outcome: "ok")
    end

    def create
      @event = staffed_event
      @participant = @event.event_participants.find(check_params[:event_participant_id])
      @pod = find_in(@event.pods, check_params[:pod_id])
      redirect_to after(record), status: :see_other
    rescue ActiveRecord::RecordInvalid => e
      @check = e.record
      render :new, status: :unprocessable_content
    end

    private

    def check_params
      @check_params ||= params.expect(deck_check: %i[event_participant_id pod_id outcome body started_at])
    end

    def record
      DeckChecks::Record.call(event: @event, judge: current_user, participant: @participant, pod: @pod,
                              outcome: check_params[:outcome], body: check_params[:body], started_at: started_at)
    end

    def started_at
      Time.iso8601(check_params[:started_at].to_s)
    rescue ArgumentError
      nil
    end

    def after(check)
      return penalty_path(check) if check.problem?

      helpers.judge_sheet_path_for(@event, @participant, pod_id: @pod&.id, tab: "checks")
    end

    def penalty_path(check)
      # The check's id, not its text: the text stays out of addresses and logs and is read again on a reload.
      fill = { player_id: @participant.player_id, back: "judge", kind: "tournament_errors", category: "deck_problem",
               deck_check: check.id }
      return polymorphic_path([:new, :organizer, @event, :infraction], fill) if @pod.nil?

      polymorphic_path([:new, :organizer, @event, @pod.round.becomes(Round), @pod, :infraction], fill)
    end
  end
end
