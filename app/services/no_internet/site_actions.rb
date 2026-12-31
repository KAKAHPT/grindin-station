# frozen_string_literal: true

module NoInternet
  # The organizer's actions of a log, done on the site by the site's own services, as Organizer mode's buttons do them.
  # The site pairs by itself. Publishing and starting the clock are written straight to the round, so nobody is told of
  # an old one. Run inside Quiet and a transaction that holds the event.
  class SiteActions
    class Refused < StandardError; end

    # What an action the tournament does not allow raises.
    REFUSALS = [Refused, Results::NotAllowed, ActiveRecord::RecordInvalid, ActiveRecord::RecordNotFound,
                ArgumentError].freeze

    # Tables a player's phone had something to say about when the computer closed their round.
    attr_reader :overruled

    def initialize(event_id, by:)
      @event_id = event_id
      @by = by
      @overruled = []
    end

    # action: one entry of a Log; at: when it happened, by the site's clock.
    def call(action, at)
      @event = Tournament.find(@event_id) # afresh: nothing remembered from the action before
      @action = action
      @at = at
      send(action.fetch("do"))
    end

    private

    def round = @event.rounds.find_by!(number: @action["round"])
    def player = @event.event_participants.find(@action["player"])
    def latest = @event.rounds.max_by(&:number)

    # The latest round while it is open: publishing, the clock, closing and undoing are about no other.
    def open_round
      round = latest
      raise Refused, "not_the_open_round" if round.nil? || round.number != @action["round"] || round.past?

      round
    end

    def publish
      round = open_round
      raise Refused, "published" if round.published?

      write(round, published: true)
    end

    def clock
      round = open_round
      raise Refused, "clock" if !round.published? || round.started?

      write(round, started_at: @at)
    end

    def write(round, **columns)
      round.update_columns(**columns, updated_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
    end

    def result
      raise Refused, "not_published" unless round.published?

      pod = round.pods.find_by!(number: @action["table"])
      winner = pod.event_participants.find(@action["winner"]) if @action["winner"]
      Events::SubmitResultJob.perform_now(type: @action["type"], event_participant: winner, round: pod.round, pod: pod,
                                          by: @by)
      close_out(pod)
    end

    # Organizer::RoundsController#close_round. The tournament's last round is closed on the site, by a person: points,
    # rankings, the feed and the Road happen there, once.
    def close
      round = open_round
      raise Refused, "not_published" unless round.published?
      raise Refused, "would_finish" if last?(round)

      settle(round)
      raise Refused, "open_tables" unless round.closable? && round.close!

      write(round, finished_at: @at)
      Audit.record(:round_closed, actor: @by, subject: round, event: @event, round_number: round.number)
    end

    def last?(round)
      return round.last_single_elimination_round? if round.is_a?(SingleEliminationRound)

      round.last_swiss_round? && @event.number_of_single_elimination_rounds.zero?
    end

    # What phones left on a table that has its result (a contest, a judge call) does not hold the round: the staff
    # closed it in the room. It is kept to be told.
    def settle(round)
      round.blocking_pods.select(&:finished?).each do |pod|
        @overruled << { "round" => round.number, "table" => pod.number }
        close_out(pod)
      end
      round.pods.reset
    end

    def close_out(pod)
      pod.clear_report_state!
      pod.judge_calls.open_or_acknowledged.find_each { |call| call.settle!(by: @by) }
    end

    # Organizer::TournamentsController#update
    def cut
      raise Refused, "cut" unless @event.swiss? && latest&.past? && latest.last_swiss_round?

      @event.update!(state: "single_elimination")
      Audit.record(:event_state_changed, actor: @by, subject: @event, event: @event, from: "swiss",
                                         to: "single_elimination")
    end

    def drop
      participant = Registrations::Drop.call(participant: player, by: @by, reason: @action["reason"] || "drop")
      participant.update_columns(dropped_at: @at) # rubocop:disable Rails/SkipsModelValidations
    end

    def undo_drop
      raise Refused, "waiting_list" if player.left_waitlist?

      Registrations::UndoDrop.call(participant: player)
    end

    # Organizer::RoundsController#destroy
    def undo_round
      last = open_round
      raise Refused, "first_round" if last.number == 1

      raise Refused, "not_the_open_round" unless last.undo!

      Audit.record(:round_undone, actor: @by, event: @event, round_number: last.number)
    end
  end
end
