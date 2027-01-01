# frozen_string_literal: true

module Rankings
  # Recomputes the stored rankings from the finished tournaments and leagues (spec M13 D11), in one
  # transaction: every ranking_contributions row is deleted and reinserted from Contributions; the
  # elo_ratings of each play pool (Event#play, M15 D6) per season (start year) and for all time (season nil) are
  # replayed from the duels of that pool's tournaments (leagues give points, never Elo) in start order (ties by id)
  # and upserted; rating rows no longer produced are deleted.
  # previous_rating and previous_games are the player's as they stood before the pool's latest tournament, worked out in
  # the same replay, so they are right whatever was corrected or finished since (1500 and 0 with no earlier game).
  # A transaction-level advisory lock keeps two rebuilds (job, rake task) from overlapping.
  class Rebuild
    BATCH = 500
    START = 1500
    RATING_COLUMNS = %i[rating peak games wins previous_rating previous_games updated_at].freeze

    def self.call = new.call

    def initialize
      @now = Time.current
      @events = Event.shown.where(type: %w[Tournament League], state: Tournament.states[:finished])
        .order(:start_time, :id).to_a
    end

    def call
      contributions, ratings = ApplicationRecord.transaction { locked { [rebuild_contributions, rebuild_ratings] } }
      { contributions: contributions, ratings: ratings, at: @now }
    end

    private

    def locked
      ApplicationRecord.connection.execute("SELECT pg_advisory_xact_lock(hashtext('rankings_rebuild'))")
      yield
    end

    def rebuild_contributions
      RankingContribution.delete_all
      rows = unique(@events.flat_map { |event| Contributions.build(event) })
      rows.each_slice(BATCH) do |batch|
        RankingContribution.insert_all!(batch.map { |row| row.merge(created_at: @now, updated_at: @now) }) # rubocop:disable Rails/SkipsModelValidations
      end
      rows.size
    end

    # One row per player and event. A unique index forbids a player twice in an event since M13; this stays as a
    # defensive guard for older data: duplicates keep the entry with the most points (the first on a tie).
    def unique(rows)
      rows.group_by { |row| row.values_at(:player_id, :event_id) }.values
        .map { |group| group.max_by { |row| row[:points] } }
    end

    def rebuild_ratings
      rows = rating_rows
      rows.each_slice(BATCH) do |batch|
        EloRating.upsert_all(batch, unique_by: %i[player_id season play], record_timestamps: false, # rubocop:disable Rails/SkipsModelValidations
                                    update_only: RATING_COLUMNS)
      end
      EloRating.where(updated_at: ...@now).delete_all
      rows.size
    end

    # One row per player, season (nil = all time) and play pool where the player played a rated pod.
    def rating_rows
      pools.flat_map do |(season, play), tournaments|
        before, now = replay(tournaments)
        now.map { |player_id, entry| rating_row(player_id, season, play, entry, before[player_id]) }
      end
    end

    # { [season, play] => the duels of each of that pool's tournaments, in order }; one replay per pool, so a Legacy
    # result never moves a pod rating (D6). All time (season nil) after the seasons.
    def pools
      duels = tournaments.index_with { |event| Duels.for_event(event) }
      tournaments.group_by(&:play).flat_map do |play, events|
        seasons = events.group_by { |event| event.start_time.year }.merge(nil => events)
        seasons.map { |season, pool| [[season, play], pool.map { |event| duels.fetch(event) }] }
      end
    end

    # A tournament without players is no one's latest (Board#latest_event reads the contributions too).
    def tournaments
      @tournaments ||=
        begin
          played = RankingContribution.distinct.pluck(:event_id).to_set
          @events.grep(Tournament).select { |event| played.include?(event.id) }
        end
    end

    # The players before the pool's latest tournament, and now.
    def replay(tournaments)
      elo = Elo.new(start: START)
      *earlier, latest = tournaments
      earlier.each { |pods| play(elo, pods) }
      before = elo.to_h
      play(elo, latest)
      [before, elo.to_h]
    end

    def play(elo, pods) = pods.each { |pod| elo.play_pod(pod) }

    def rating_row(player_id, season, play, entry, before)
      { player_id: player_id, season: season, play: play, rating: decimal(entry[:rating]), peak: decimal(entry[:peak]),
        games: entry[:games], wins: entry[:wins], previous_rating: before ? decimal(before[:rating]) : START,
        previous_games: before ? before[:games] : 0, created_at: @now, updated_at: @now }
    end

    def decimal(value) = BigDecimal(value.to_s).round(2)
  end
end
