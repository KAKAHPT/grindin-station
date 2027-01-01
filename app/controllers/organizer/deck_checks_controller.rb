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
      @pod = table(check_params[:pod_id])
      check = record
      redirect_to after(check), status: :see_other, flash: said_of_time(check)
    rescue ActiveRecord::RecordInvalid => e
      @check = e.record
      render :new, status: :unprocessable_content
    end

    private

    def check_params
      @check_params ||= params.expect(deck_check: %i[event_participant_id pod_id outcome body started_at
                                                     give_time minutes known_time])
    end

    # nil when the table went with its round while the check was open (undone, or its pairings made again).
    def table(id)
      find_in(@event.pods, id) if Pod.exists?(id: id)
    end

    def record
      DeckChecks::Record.call(event: @event, judge: current_user, participant: @participant, pod: @pod,
                              outcome: check_params[:outcome], body: check_params[:body], started_at: started_at,
                              time: time_to_give)
    end

    # The minutes for the table and what the form said it had got already, while the switch was on.
    def time_to_give
      return unless check_params[:give_time] == "1"

      { minutes: check_params[:minutes], known: check_params[:known_time].to_i }
    end

    # table_time: tells it from any other notice still to be shown (deck_checks/_said).
    def said_of_time(check)
      case check.no_time
      when :over then { alert: t("organizer.judge_tools.check.time_over"), table_time: true }
      when :had_time
        { alert: t("organizer.judge_tools.check.time_had", count: DeckChecks::TableTime.new(check.pod).given),
          table_time: true }
      else check.time_given ? { notice: extra_time_words(check.pod), table_time: true } : {}
      end
    end

    def extra_time_words(pod)
      t("rounds.extra_time_set", table: helpers.judge_table_name(pod), minutes: pod.extra_time)
    end

    def started_at
      Time.iso8601(check_params[:started_at].to_s)
    rescue ArgumentError
      nil
    end

    def after(check)
      return penalty_path(check) if check.problem?

      helpers.judge_sheet_path_for(@event, @participant, pod_id: check.pod_id, tab: "checks")
    end

    def penalty_path(check)
      # The check's id, not its text: the text stays out of addresses and logs and is read again on a reload.
      fill = { player_id: @participant.player_id, back: "judge", kind: "tournament_errors", category: "deck_problem",
               deck_check: check.id }
      return polymorphic_path([:new, :organizer, @event, :infraction], fill) if check.pod.nil?

      polymorphic_path([:new, :organizer, @event, check.pod.round.becomes(Round), check.pod, :infraction], fill)
    end
  end
end
