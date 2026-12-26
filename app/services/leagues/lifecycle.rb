# frozen_string_literal: true

module Leagues
  # The league's steps the organizer takes (start, close, reopen, cut, finish) and the one that happens by
  # itself: a closing league is closed once its last table is settled.
  module Lifecycle
    extend self

    class NotAllowed < StandardError; end

    def start(league, by:)
      league.with_lock do
        refuse("not_startable") unless league.registration_open? || league.registration_closed?
        # Started after its end date it would show "In play" with no table to open (owner on staging, 2026-12-13).
        refuse("ended") if league.past_end?
        move(league, :play, by)
      end
      Discord::AnnounceJob.later(league, "started")
      league
    end

    # No table can be opened or joined any more. Waiting tables are voided; the full ones play to the end,
    # and the league is closed when the last of them is settled (at once when there is none).
    def close(league, by:) # rubocop:disable Metrics/MethodLength
      League.transaction do
        league.lock!(Round::STEP_LOCK) # first, as Tables::Join
        refuse("not_in_play") unless league.play?
        # Each table is locked and looked at again: one a 4th player filled meanwhile plays to the end.
        league.league_tables.waiting.find_each do |table|
          table.lock!
          next unless table.waiting?

          table.release_seats!
          table.update!(state: "closed")
        end
        move(league, :closing, by, validate: false)
        settle_closing(league)
      end
      Discord::AnnounceJob.later(league, "closed")
    end

    def settle_closing(league)
      return unless league.closing?
      return if league.league_tables.filled.includes(pod: [:seatings, { round: :results }]).any?(&:in_play?)
      return if league.league_tables.correction_pending.exists?

      write(league, :closed, validate: false)
      Audit.record(:event_state_changed, subject: league, event: league, from: "closing", to: "closed")
    end

    # Back to play, while the cut has not started.
    def reopen(league, by:)
      league.with_lock do
        refuse("not_closed") unless league.closing? || league.closed?
        refuse("cut_started") if league.rounds.exists?(type: "LeagueCutRound")
        move(league, :play, by, validate: false)
      end
    end

    # The top cut, of the largest size the qualified field fills; with no cut possible (or none wanted) the
    # league finishes by the standings. Locked, as finish: of two staff pressing at once the second is refused.
    # size: the cut the page showed; with players gone or the minimum of games changed since, nothing is done.
    def make_cut(league, by:, size: nil)
      league.with_lock do
        check_closed(league)
        now = league.cut_size_for_field
        refuse("cut_changed") if size && size != now
        next finish(league, by: by) if now.zero?

        league.update_column(:top_cut_size, now) # rubocop:disable Rails/SkipsModelValidations
        move(league, :finals, by)
      end
      Discord::AnnounceJob.later(league, "cut") if league.finals?
      league
    end

    def finish(league, by:)
      league.with_lock do
        check_closed(league)
        move(league, :finished, by, validate: false)
      end
    end

    # Off the site for good, as a tournament's Cancel (only an admin restores it).
    def cancel(league, by:)
      league.with_lock do
        refuse("transition") unless league.available_states.key?("canceled")
        move(league, :canceled, by, validate: false)
      end
      Events::Control.tell_players_canceled(league, by: by)
    end

    private

    def check_closed(league)
      # First: a request still to answer is also what keeps a closing league from closing.
      refuse("corrections_pending") if league.league_tables.correction_pending.exists?
      refuse("still_closing") if league.play? || league.closing?
      refuse("not_closed") unless league.closed?
    end

    def refuse(key)
      raise NotAllowed, key
    end

    # Closing, reopening and finishing go on with an old setting that is no longer valid (the server's invite gone with
    # the bot): the step itself was checked above.
    def write(league, state, validate:)
      league.state = state
      league.save!(validate: validate)
    end

    def move(league, state, by, validate: true)
      from = league.state
      write(league, state, validate: validate)
      Audit.record(:event_state_changed, actor: by, subject: league, event: league, from: from, to: state.to_s)
      league
    end
  end
end
