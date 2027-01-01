# frozen_string_literal: true

module Organizer
  class ResultsController < OrganizerController # rubocop:disable Metrics/ClassLength
    include RoundGone

    # Somebody else entered another result since this page was drawn.
    class Replacing < StandardError; end

    allow_roles :organizer, :judge, :scorekeeper, except: :timeout
    allow_roles :organizer, :judge, only: :timeout

    def new
      load_pod_context
      @result = Result.new(round: @round)
      @warning = correction_warning
    end

    def create # rubocop:disable Metrics/AbcSize
      load_pod_context
      event_participant = load_participant(@pod) if result_params[:event_participant_id].present?
      return render_confirmation if unconfirmed_correction?
      return winner_missing if event_participant.nil? && result_params[:type] != "Draw"

      waiting = latest_round
      submit(event_participant)
      redirect_to round_page, notice: saved_notice(waiting)
    rescue Replacing
      show_again(replacing_message)
    rescue Results::NotAllowed => e
      refuse_result(e)
    rescue StandardError => e
      result_failed(e)
    end

    # "Time called" on a top-cut table: applies the event's timeout rule.
    def timeout
      load_pod_context
      rule = @tournament.top_cut_timeout_rule
      Pod.transaction do
        Results::Timeout.call(pod: @pod, by: current_user)
        close_out_table if rule == "highest_seed_advances"
      end
      redirect_to [:organizer, @tournament, @round.becomes(Round)], notice: t("results.timeout_applied.#{rule}")
    rescue ArgumentError, Results::NotAllowed => e
      redirect_to [:organizer, @tournament, @round.becomes(Round)], alert: timeout_message(e)
    end

    private

    # [id, number] of the latest round: it changes when a correction draws the waiting one again.
    def latest_round = Round.where(event_id: @tournament.id).order(number: :desc).pick(:id, :number)

    def saved_notice(waiting)
      return t("flash.notice.result_submitted") if latest_round == waiting

      t("flash.notice.result_redrawn", round: latest_round.last)
    end

    # Back to the round. The result dialog posts without Turbo (a full page load, which lands at the top), so it
    # returns to its table's card; a Turbo post (the card's own Confirm) morphs in place and keeps the scroll.
    def round_page
      turbo = request.headers["Accept"].to_s.include?("turbo-stream")
      [:organizer, @tournament, @round.becomes(Round), { anchor: ("pod_#{@pod.id}_state" unless turbo) }]
    end

    def load_pod_context
      @tournament = load_tournament
      @round = load_round(@tournament)
      @pod = load_pod(@round)
    end

    # The exception's text can carry SQL or internals: it goes to the log, the organiser gets a generic line.
    def result_failed(error)
      raise error if @round.nil? # the address names no table of this event: 404, as everywhere else

      Rails.logger.error("Result not saved: #{error.class}: #{error.message}")
      Rails.error.report(error, handled: true)
      redirect_to [:organizer, @tournament, @round.becomes(Round)], alert: t("flash.alert.result_failed")
    end

    def refuse_result(error) = show_again(t("results.not_allowed.#{error.message}"))
    def winner_missing = show_again(t("results.pick_winner"))

    # The dialog's own layout: it draws the form's buttons.
    def show_again(message)
      flash.now[:alert] = message
      draw_the_dialog
    end

    # Plain Result (not the STI subclass) so the form keeps posting to the results route; what was picked stays.
    def draw_the_dialog
      @result = Result.new(round: @round)
      @result.assign_attributes(type: result_params[:type], event_participant_id: result_params[:event_participant_id])
      @warning = correction_warning
      render :new, status: :unprocessable_content, layout: modal_layout
    end

    # The page showed another result than the table has now (seen), and this one is not that one.
    def replacing?(event_participant)
      return false if params[:seen].blank?

      now = @pod.result_mark
      wanted = result_params[:type] == "Draw" ? "draw" : event_participant&.id
      now != "none" && now != params[:seen] && now != wanted
    end

    def replacing_message
      winner = @pod.event_participants.find { |participant| participant.id == @pod.result_mark }
      return t("results.replacing_draw") unless winner

      t("results.replacing_win", name: winner.name)
    end

    def timeout_message(error)
      error.is_a?(Results::NotAllowed) ? t("results.not_allowed.#{error.message}") : error.message
    end

    def close_out_table
      @pod.clear_report_state!
      @pod.judge_calls.open_or_acknowledged.find_each { |call| call.settle!(by: current_user) }
    end

    # A staff result overrides the players' report: their pending result, confirmations and dispute
    # are dropped and the table's open judge calls are closed.
    # In turn with whoever closes the last round: the final places count this result or are worked out again.
    def submit(event_participant)
      @tournament.with_lock(Round::STEP_LOCK) do
        @pod.with_lock do
          raise Replacing if replacing?(event_participant)

          Events::SubmitResultJob.perform_now(
            type: result_params[:type],
            event_participant: event_participant, round: @round, pod: @pod, by: current_user,
            games: Results::Apply.games_param(result_params[:type], result_params[:games])
          )
          close_out_table
        end
      end
    end

    # Correcting a closed round once a later round is out needs an explicit confirm.
    def correction_warning
      Results::Apply.warning_for(@pod) if @round.finished_at.present?
    end

    def unconfirmed_correction?
      correction_warning.present? && params[:confirm] != "1"
    end

    def render_confirmation = draw_the_dialog

    def load_tournament
      Tournament.staffed_by(current_user).find(path_tournament_id)
    end

    def load_round(tournament)
      round_there(tournament, params[:round_id])
    end

    def load_pod(round)
      round.pods.find params[:pod_id]
    end

    def load_participant(pod)
      pod.event_participants.find result_params[:event_participant_id]
    end

    # games: a 1v1 score as "won-lost-drawn" ("2-1-0"), the winner's for a Win, both players' for a Draw.
    def result_params
      params.expect(result: [
                      :type,
                      :event_participant_id,
                      :games
                    ])
    end
  end
end
