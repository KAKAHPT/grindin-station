# frozen_string_literal: true

module NoInternet
  # "Use this computer": the site's version differs and a person chose the computer's, whole. Its rounds, tables,
  # results and drops are written exactly as they were played: people sat at those tables. No pairing runs; a new
  # table's seats are marked as set by a person. What is the same on both sides stays as it is.
  class KeepAsPlayed
    # reason: why it cannot be written (Played#problem), or "changed" when the site is no longer the version shown.
    class Impossible < StandardError; end

    # The site's version, saved before anything is touched.
    attr_reader :site_before

    # seen: the code of the site's version the person was shown when they chose.
    def initialize(event_id, log:, played:, by:, seen:)
      @event_id = event_id
      @log = log
      @played = played
      @by = by
      @seen = seen
    end

    # The block, still inside the transaction, saves what goes with it.
    def call # rubocop:disable Metrics/MethodLength -- one transaction
      SiteWrite.call(@event_id, keep: true) do
        @event = Tournament.find(@event_id)
        site = Fingerprint.data(@event)
        raise Impossible, "changed" unless Fingerprint.digest(site) == @seen

        problem = @played.problem(@event, site)
        raise Impossible, problem if problem

        @site_before = Snapshot.build(@event)
        write(site)
        raise "the site is not as played" unless Fingerprint.of(@event) == @log.end

        yield self
      end
    end

    private

    def write(site)
      @hours = Hours.new(@event, @log)
      players(site["players"])
      end_judge_calls
      rounds(site["rounds"])
      @event.update_columns(state: @played.state, rounds_count: @played.rounds.size, updated_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
    end

    # Fixed tables in two steps: no two players may have the same one, not even between two writes.
    def players(site)
      changed = @played.players.reject { |id, player| player == site[id] }
      entries = @event.event_participants.where(id: changed.keys)
      entries.update_all(fixed_table: nil, updated_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
      entries.each { |entry| entry.update_columns(**entry_columns(entry, changed[entry.id])) } # rubocop:disable Rails/SkipsModelValidations
    end

    def entry_columns(entry, player)
      columns = { fixed_table: player["fixed_table"] }
      return columns if entry.dropped? == player["dropped"]

      drop = @hours.drop(entry.id)
      columns.merge(dropped: player["dropped"], dropped_at: (drop.first if player["dropped"]),
                    drop_reason: (drop.last if player["dropped"]))
    end

    def end_judge_calls = @event.judge_calls.open_or_acknowledged.find_each { |call| call.close!(by: @by) }

    # From the first round that differs on. Those rounds are opened first and closed again one by one, so each keeps the
    # standings of its own moment.
    def rounds(site) # rubocop:disable Metrics/AbcSize
      first = @played.rounds.each_index.find { |index| @played.rounds[index] != site[index] } || @played.rounds.size
      later = @event.rounds.where("number > ?", first).order(:number).to_a
      later.each { |round| open_again(round) }
      ::Standings::Snapshot.discard(@event, first + 1)
      gone(later, first)
      @played.rounds.drop(first).each { |played| PlayedRound.new(@event, played, by: @by, hours: @hours).write }
    end

    def open_again(round)
      @hours.keep(round)
      round.update_columns(finished_at: nil) # rubocop:disable Rails/SkipsModelValidations
    end

    # The rounds the computer does not have, or has as another kind (a cut round where a swiss one was played).
    def gone(later, first)
      kinds = @played.rounds.drop(first).to_h { |round| [round["number"], round["type"]] }
      later.reverse_each { |round| Rounds::Undo.remove(round) unless kinds[round.number] == round.type }
    end
  end
end
