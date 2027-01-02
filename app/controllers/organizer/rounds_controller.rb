# frozen_string_literal: true

module Organizer
  class RoundsController < OrganizerController # rubocop:disable Metrics/ClassLength
    include RoundGone

    allow_roles :organizer, :judge, :scorekeeper, :caster, only: %i[index show print slips]
    allow_roles :organizer, :judge, :scorekeeper, only: %i[update finished_tables]
    allow_roles :organizer, :judge, except: %i[index show print slips update finished_tables]

    layout "print", only: %i[print slips]

    # The Rounds tab's own address: the latest round, or the Overview before the first one.
    def index
      event = load_tournament
      latest = event.rounds.max_by(&:number)
      redirect_to(latest ? [:organizer, event, latest.becomes(Round)] : [:organizer, event])
    end

    def show
      event = load_tournament
      @round = load_round(event)
      load_pairings
    end

    def print
      load_printable
    end

    def slips
      load_printable
    end

    def update
      event = load_tournament
      return redirect_to([:organizer, event], alert: t("flash.alert.not_allowed")) if event.canceled?

      @round = load_round(event)

      case round_params[:action]
      when "publish" then publish(event)
      when "start" then start(event)
      when "close"
        # Closed already (a page left open, a second click): closing again would start another round.
        @round.past? ? back_to_closed_round(event) : close_round(event)
      else
        head :unprocessable_content
      end
    end

    # Hide finished: kept for the whole tournament, so the TV screen follows it too. An older event whose settings are
    # no longer valid can use it all the same.
    def finished_tables
      event = load_tournament
      @round = load_round(event)
      event.update_columns(hide_finished_tables: params[:hide] == "true") # rubocop:disable Rails/SkipsModelValidations
      LiveBroadcasts.refresh_round(@round.id, request_id: Turbo.current_request_id)
      LiveBroadcasts.refresh_pairings(event.id)
      redirect_to [:organizer, event, @round.becomes(Round)]
    end

    # Undoing round 1 takes the start back too: the tournament is before it again, on the Roster, where whoever was
    # missing is added.
    def destroy
      event = load_tournament
      return redirect_to([:organizer, event], alert: t("flash.alert.not_allowed")) if event.canceled?

      round = load_round(event)
      if round.number != event.rounds.maximum(:number)
        return redirect_to [:organizer, event, round.becomes(Round)], alert: t("rounds.cannot_undo_older")
      end
      return not_undone(event, round) unless round.undo!

      event.reload
      bring_back_the_cut(event) if round.is_a?(SingleEliminationRound)
      Audit.record(:round_undone, event: event, round_number: round.number)
      latest = event.rounds.reload.max_by(&:number)
      return redirect_to([:organizer, event, latest.becomes(Round)], notice: t("flash.notice.round_rollback")) if latest

      redirect_to [:organizer, event, :event_participants, { layout: "application" }],
                  notice: t("flash.notice.start_taken_back")
    end

    private

    # A cut made smaller because players had left (Tournament#cut_that_fits) is the announced one again once undone.
    def bring_back_the_cut(event)
      return unless event.swiss?

      # The line of the cut itself: a finish taken back writes one to single_elimination too.
      made = AuditEvent.where(event: event, action: "event_state_changed")
        .where("data ->> 'from' = 'swiss' AND data ->> 'to' = 'single_elimination'").order(:created_at).last
      was = made&.data&.dig("cut_was")
      event.update_columns(top_cut_size: was) if was # rubocop:disable Rails/SkipsModelValidations -- locked by now
    end

    def publish(event)
      step(event, published: true) { !@round.published? }
      redirect_to [:organizer, event, @round.becomes(Round)], notice: t("flash.notice.round_published")
    end

    # A page left open: the clock already running, or the round closed, stays as it is.
    def start(event)
      started = step(event, started_at: Time.current) { @round.published? && !@round.started? && !@round.past? }
      redirect_to [:organizer, event, @round.becomes(Round)], notice: (t("flash.notice.round_started") if started)
    end

    # One at a time, with the round read again: not while a player leaves, which makes its pairings again.
    def step(event, **attributes)
      event.with_lock(Round::STEP_LOCK) do
        @round = load_round(event)
        yield && @round.update!(attributes)
      end
    end

    # Two staff at once: it was undone already, or closed and another one followed, or the event ended with it.
    def not_undone(event, round)
      latest = event.reload.rounds.max_by(&:number)
      return redirect_to([:organizer, event], alert: t("rounds.taken_back")) unless latest

      reason = "finished" if event.finished?
      reason ||= "older" if latest.number > round.number
      redirect_to [:organizer, event, latest.becomes(Round)], alert: (t("rounds.cannot_undo_#{reason}") if reason)
    end

    def load_printable
      @event = load_tournament
      @round = load_round(@event)
      @pods = @round.pods.order(:number).preload(seatings: { event_participant: { player: :user } })
    end

    def load_pairings
      @pods = load_pods(@round)
    end

    # Closing sets finished_at, which advances a swiss round to the next (unpublished) one.
    def close_round(event)
      return refuse_close unless @round.closable?
      return @round.past? ? back_to_closed_round(event) : refuse_close unless @round.close!

      Audit.record(:round_closed, subject: @round, event: event, round_number: @round.number)
      latest = event.rounds.reload.max_by(&:number)
      redirect_to [:organizer, event, latest.becomes(Round)], notice: closed_notice(event.reload, latest)
    rescue ActiveRecord::RecordNotFound
      load_round(event) # undone by somebody else at this moment: to the round there is (RoundGone)
      raise
    end

    def closed_notice(event, latest)
      return t("rounds.tournament_finished") if event.finished?

      latest == @round ? t("rounds.closed") : t("rounds.next_round_created")
    end

    def refuse_close
      flash.now[:alert] = t("rounds.cannot_close", tables: @round.blocking_pods.map(&:number).join(", "))
      load_pairings
      render :show, status: :unprocessable_content
    end

    def back_to_closed_round(event) = redirect_to([:organizer, event, @round.becomes(Round)])

    def round_params
      params.expect(round: [:action])
    end

    def load_tournament
      Tournament.staffed_by(current_user).with_attached_cover.find(path_tournament_id)
    end

    def load_round(tournament)
      round_there(tournament, params[:id])
    end

    def load_pods(round)
      # In order: without it the database gives a table that changed (a judge called, a result) after the others.
      round.pods.order(:number)
        .preload(:event, :judge_calls, { round: :results },
                 seatings: { event_participant: WhoHelper::WHO }, event_participants: WhoHelper::WHO)
    end
  end
end
