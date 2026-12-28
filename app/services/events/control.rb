# frozen_string_literal: true

module Events
  # A site admin closes, reopens, cancels or puts back any organizer's event (owner, 2026-12-22), from its page on
  # /admin/events. Closing keeps the event on the site; canceling hides it and deletes nothing. The organizer always
  # hears of it. The state is written on its own, so an event with an old invalid field can be closed or canceled too.
  module Control # rubocop:disable Metrics/ModuleLength -- the four steps of two kinds of event
    extend self

    STEPS = %w[close reopen cancel restore].freeze
    NOTICES = { "close" => "event_closed", "reopen" => "event_reopened", "cancel" => "event_canceled",
                "restore" => "event_restored" }.freeze
    HIDING = %w[cancel restore].freeze
    ENDING = %w[close cancel].freeze
    # The step would break a rule elsewhere: nothing is changed.
    class Refused < StandardError; end

    # The steps the event's state allows now, in STEPS order.
    def steps(event)
      { "close" => closing(event), "reopen" => reopening(event), "cancel" => cancelable?(event),
        "restore" => event.canceled? }.select { |_, allowed| allowed }.keys
    end

    # What closing means now: "registration", "tournament" (over, by the standings), "league" (no new tables),
    # "league_final" (over, by the standings or the cut); nil when there is nothing to close.
    def closing(event) # rubocop:disable Metrics/CyclomaticComplexity -- one line per meaning
      return "registration" if event.registration_open?
      return ("tournament" if played?(event)) if event.is_a?(Tournament)
      return "league" if event.play? && event.play_mode_open_tables?

      "league_final" if event.finals? || finishable?(event)
    end

    # What reopening means now: "registration", "tournament" (back to its last round) or "league" (back to play).
    def reopening(event)
      return "registration" if event.registration_closed?
      return ("tournament" if Tournaments::Reopen.allowed?(event)) if event.is_a?(Tournament)

      "league" if (event.closing? || event.closed?) && !event.rounds.exists?(type: "LeagueCutRound")
    end

    # nil when the step was taken; else why not, and nothing changed: "not_now" (the event's state does not allow
    # it) or "euro_tickets" (its European Championship tickets were given to other events meanwhile).
    def take(event, step, by:, tell_players: false) # rubocop:disable Metrics/MethodLength
      under_euro(event, step) do
        event.with_lock do
          raise Refused, "not_now" unless steps(event).include?(step)

          send(step, event, by)
          end_hold(event, by) if step.in?(ENDING)
          tell(event, step, tell_players)
        end
      end
      nil
    rescue Leagues::Lifecycle::NotAllowed
      "not_now"
    rescue Refused => e
      e.message
    end

    # The latest round while a table of it has no result (or it is not out yet): finishing the event undoes it.
    def unfinished_round(event)
      round = event.rounds.order(:number).last
      return if round.nil? || round.past?

      round unless round.published? && results_in(round).all?
    end

    # For each table of a round, whether it has its result.
    def results_in(round) = round.pods.preload(:seatings, round: :results).map { |pod| pod.report_status == :completed }

    # The accounts of the players still in: who hears of a cancel when the admin says so.
    def player_user_ids(event)
      event.event_participants.where(dropped: false).joins(:player).where.not(players: { user_id: nil })
        .distinct.pluck("players.user_id")
    end

    # Who hears that the organizer canceled it: the players still in, without the one who does it.
    def told_when_canceled(event, by:) = player_user_ids(event) - [by.id]

    # The organizer canceled it: the players still in hear it under the bell, in place of "You are registered"; an
    # admin's restore finds them by this notice (#told_of_cancel).
    def tell_players_canceled(event, by:)
      told = told_when_canceled(event, by: by)
      Notification.where(subject_type: "EventParticipant", subject_id: event.event_participants.select(:id),
                         kind: %w[registered waitlisted], user_id: told).delete_all
      Notify.create_for(told, kind: NOTICES.fetch("cancel"), subject: event)
    end

    # The state the event was canceled from; without a record of it (the audit log keeps a year), the one its rounds
    # say it was in.
    def state_before(event)
      record = AuditEvent.where(action: "event_state_changed", event_id: event.id)
        .where("data ->> 'to' = 'canceled'").recent.first
      from = record&.data&.fetch("from", nil)
      event.class.states.key?(from) && Event::HIDDEN_STATES.exclude?(from) ? from : state_from_rounds(event)
    end

    private

    # A closed league, unless a correction still waits for its organizer's answer.
    def finishable?(league) = league.closed? && !league.league_tables.correction_pending.exists?

    def cancelable?(event) = !event.canceled? && event.transitions[event.state].include?(:canceled)

    # Being played with at least one round that counts: with none, everybody's place would be a draw of lots.
    def played?(event)
      return false unless event.swiss? || event.single_elimination?

      event.rounds.finished.exists? || (last_round(event) && !unfinished_round(event)) || false
    end

    def last_round(event) = event.rounds.order(:number).last

    def close(event, by)
      case closing(event)
      when "registration" then move(event, "registration_closed", by)
      when "tournament" then finish_tournament(event, by)
      when "league" then Leagues::Lifecycle.close(event, by: by)
      when "league_final" then finish_league(event, by)
      end
    end

    def finish_tournament(event, by)
      settle_last_round(event, by)
      move(event, "finished", by)
      Tournaments::FinishTournamentJob.perform_now(event)
    end

    # A finished event keeps no round open, and every closed round has all its results (standings, tiebreakers, circuits
    # and rankings count on it): the round being played closes when it is complete, else it is undone, as its
    # organizer's Undo does.
    def settle_last_round(event, by)
      round = last_round(event)
      return if round.nil? || round.past?
      # A cut table whose winner was disqualified: its staff choose another first, or the champion would be anybody.
      raise Refused, "not_now" if winnerless_tables(round).any?

      unfinished_round(event) ? undo_round(event, round, by) : close_round(round, by)
      event.judge_calls.open_or_acknowledged.find_each do |call|
        call.update!(status: "unanswered", closed_at: Time.current)
      end
      event.rounds.reset
    end

    def winnerless_tables(round)
      round.pods.preload(:seatings, round: :results).select { |pod| round.winnerless?(pod) }
    end

    # Without the round's own step to the next one.
    def close_round(round, by)
      round.update_columns(finished_at: Time.current, updated_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
      ::Standings::Snapshot.call(round.event, round) if round.is_a?(SwissRound)
      Audit.record(:round_closed, actor: by, subject: round, event: round.event, round_number: round.number)
    end

    def undo_round(event, round, by)
      round.remove_with_tables
      Audit.record(:round_undone, actor: by, event: event, round_number: round.number)
    end

    def finish_league(event, by)
      return Leagues::Lifecycle.finish(event, by: by) if event.closed?

      settle_last_round(event, by)
      move(event, "finished", by)
      Leagues::FinishLeagueJob.perform_now(event)
    end

    def reopen(event, by)
      case reopening(event)
      when "registration" then move(event, "registration_open", by)
      when "tournament" then Tournaments::Reopen.call(event, by: by)
      when "league" then Leagues::Lifecycle.reopen(event, by: by)
      end
    end

    # A computer was running it without internet: an event that is over is held by nobody. What that computer sends
    # later is compared as ever.
    def end_hold(event, by)
      return unless event.no_internet_held?

      hold = NoInternet::Hold.release(event, reason: "event_over", by: by)
      Audit.record(:emergency_hold_taken_back, actor: by, subject: hold, event: event, number: hold&.number)
    end

    def cancel(event, by) = move(event, "canceled", by)

    # What went on while it was canceled is caught up with: a place freed goes to the waiting list, and a closing
    # league whose last table was settled closes.
    def restore(event, by)
      move(event, state_before(event), by)
      event.fill_from_waitlist!
      Leagues::Lifecycle.settle_closing(event) if event.is_a?(League)
    end

    def state_from_rounds(event)
      if event.is_a?(League)
        return "finals" if event.rounds.exists?(type: "LeagueCutRound")

        return event.rounds.exists? || event.league_tables.exists? ? "play" : "registration_closed"
      end
      return "single_elimination" if event.rounds.exists?(type: "SingleEliminationRound")

      event.rounds.exists? ? "swiss" : "registration_closed"
    end

    # A canceled event gives its championship tickets back to its organizer (Euro::Ledger): it comes back only while
    # they still fit. The championship is locked first, as every writer of tickets does.
    def under_euro(event, step, &block)
      entry = Euro::Event.accepted.find_by(event_id: event.id) if step == "restore"
      return Event.transaction(&block) unless entry

      Euro::Championship.current.with_lock do
        yield
        take_tickets_back(entry.role)
      end
    end

    # Out of the organizer's share, or out of the country's pool when their role has ended: such a role holds what its
    # events hold (Euro::Roles::Remove).
    def take_tickets_back(role)
      ledger = Euro::Ledger.new
      room = role.active? ? ledger.room(role) : ledger.pool_free(role.country)
      raise Refused, "euro_tickets" if room.negative?

      role.update_columns(tickets: ledger.used(role)) if role.regional_to? && !role.active? # rubocop:disable Rails/SkipsModelValidations
    end

    def move(event, state, by)
      from = event.state
      event.update_columns(state: event.class.states.fetch(state), updated_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
      Audit.record(:event_state_changed, actor: by, subject: event, event: event, from: from, to: state,
                                         by_admin: true)
    end

    # The organizer always; on a cancel the players still in when the admin says so; on a restore whoever was told of
    # the cancel. A cancel and its restore take each other's older notices away.
    def tell(event, step, tell_players)
      told = [event.event_organizer.user_id]
      told += player_user_ids(event) if step == "cancel" && tell_players
      told += told_of_cancel(event) if step == "restore"
      clear_notices(event, told) if step.in?(HIDING)
      Notify.create_for(told, kind: NOTICES.fetch(step), subject: event)
    end

    def clear_notices(event, told)
      notices = Notification.where(subject: event)
      notices.where(kind: "event_restored").or(notices.where(kind: "event_canceled", user_id: told)).delete_all
    end

    # Nobody but the organizer while their account is suspended: the event is still off the site, and the players'
    # notice of the cancel stays.
    def told_of_cancel(event)
      event.hidden_from_public? ? [] : Notification.where(kind: "event_canceled", subject: event).pluck(:user_id)
    end
  end
end
