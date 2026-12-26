# frozen_string_literal: true

module Feeds
  # {tid, name, url, state, updated, starts_at, ends_at, startingPoints, wagerPercentage, drawRule ("split" or "lost"),
  # minGames, topCut, playing, players, games, cut}. Times are epoch seconds.
  # players: the standings in order, {id, name, commander, rank, points, played, won, drawn, lost} (league games only).
  # games: every settled game in the order it counted for the points, {game, start, end, seats, winner}; seats are
  # places in players (0 = the first) in seat order, winner one of them or nil for a draw. playing: when each game
  # still without a result started. cut: [{round, tables: [{table, status, winner, players}]}], players as in seats.
  # With the standings hidden until the end (M14) nobody and no game is listed before it. For a key (profiles:, see
  # PublicProfiles) a player has profile instead of id.
  class LeagueLive
    def self.call(league, updated:, base_url: "", profiles: nil) = new(league, profiles).to_h(updated, base_url)

    def initialize(league, profiles = nil)
      @league = league
      @profiles = profiles
      @standings = league.standings_hidden? ? [] : league.standings_order
      @place = @standings.each_with_index.to_h { |participant, index| [participant.id, index] }
    end

    def to_h(updated, base_url)
      { tid: @league.slug, name: @league.name,
        url: base_url + Rails.application.routes.url_helpers.league_path(@league.slug),
        state: @league.state, updated: Feeds.epoch(updated) }
        .merge(dates, rules, playing: playing, players: players, games: games, cut: cut)
    end

    private

    def dates
      return { starts_at: nil, ends_at: nil } if @league.date_tba

      { starts_at: Feeds.epoch(@league.start_time), ends_at: Feeds.epoch(@league.end_time) }
    end

    def rules
      { startingPoints: @league.starting_points, wagerPercentage: @league.wager_percentage.to_f,
        drawRule: @league.draw_rule, minGames: @league.min_games_for_cut, topCut: @league.top_cut_size.to_i }
    end

    def playing
      @league.rounds.play_rounds.where(finished_at: nil).where.not(started_at: nil).order(:started_at)
        .pluck(:started_at).map(&:to_i)
    end

    def players
      @standings.each.with_index(1).map do |participant, rank|
        { **who(participant), name: participant.name, commander: Feeds.commander(@league, participant),
                              rank: rank, points: participant.league_score.round }.merge(record(participant))
      end
    end

    def who(participant)
      @profiles ? { profile: @profiles.of(participant.player.user) } : { id: participant.player_id }
    end

    # Settled league games only: the cut has its own results.
    def record(participant)
      results = participant.results.select { |result| result.round.is_play_round? }
      won = results.grep(Win).size
      drawn = results.grep(Draw).size
      { played: results.size, won: won, drawn: drawn, lost: results.size - won - drawn }
    end

    def games
      return [] if @standings.empty?

      Scoring::PointWager.new(@league).settled_pods.filter_map do |pod, results|
        seats = seats(pod)
        game(pod.round, seats, results) if seats.all?
      end
    end

    # One winner, as Scoring::PointWager pays the pot; anything else is a draw.
    def game(round, seats, results)
      winners = results.select { |_, result| result.is_a?(Win) }.keys
      { game: round.number, start: Feeds.epoch(round.started_at || round.created_at),
        end: Feeds.epoch(round.finished_at || round.created_at),
        seats: seats, winner: (@place[winners.first] if winners.one?) }
    end

    def cut
      return [] if @standings.empty?

      @league.rounds.where(type: "LeagueCutRound").order(:number).includes(:results, pods: :seatings).map do |round|
        { round: Feeds.round_label(round), tables: round.pods.sort_by(&:number).map { |pod| cut_table(pod) } }
      end
    end

    def cut_table(pod)
      won = pod.current_results.find { |result| result.is_a?(Advance) || result.is_a?(Win) }
      { table: pod.number, status: pod.finished? ? "Completed" : "Active",
        winner: (@place[won.event_participant_id] if won), players: seats(pod).compact }
    end

    def seats(pod) = pod.seatings.sort_by(&:order).map { |seating| @place[seating.event_participant_id] }
  end
end
