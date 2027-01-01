# frozen_string_literal: true

module Rankings
  # The /rankings tables (spec M13 D1–D10) read from ranking_contributions and elo_ratings, narrowed by the URL
  # filters. Filters are normalised (unknown values ignored); country and team always match the player's current
  # account (ruling R1), the Teams tab groups by the team stored on the contributions. Ratings never change with the
  # filters (D6): a filtered leaderboard lists the season rating of the players with a matching contribution.
  # Leagues give ranking points and no Elo: the leaderboard, its players and its averages are of tournaments only.
  # Every table shows one format (Event#play), cEDH unless another is asked for: they are rated apart (M15 D6) and
  # never added up. A multiplayer format without leaderboards (FormatCounts) can only be asked for by an admin, from
  # Admin → Formats (hidden?).
  # Only players with an account are listed (2026-11-25): a player added by name is a new player
  # in each event, so their points never add up. They still count as opponents in the stored ratings.
  class Board # rubocop:disable Metrics/ClassLength -- filters, options and three tables of one page
    DEFAULT_PLAY = FormatCounts::CEDH
    TEAM_SIZE = 5
    CUT_BONUS = 15
    WIN_BONUS = 30
    PROVISIONAL = 10
    START = 1500
    AVATAR = { avatar_attachment: { blob: { variant_records: { image_attachment: :blob } } } }.freeze

    PointsRow = Data.define(:player, :user, :points, :wins, :top_cuts)
    EloRow = Data.define(:player, :user, :rating, :provisional)
    TeamRow = Data.define(:team, :points)
    # The viewer's own place (2026-12-10): the place and the top share in whole percent (rounded up).
    Standing = Data.define(:row, :position, :top)
    POINTS_COLUMNS = [
      "ranking_contributions.player_id", "SUM(ranking_contributions.points)",
      "COUNT(*) FILTER (WHERE ranking_contributions.won)", "COUNT(*) FILTER (WHERE ranking_contributions.made_cut)"
    ].map { |column| Arel.sql(column) }.freeze

    # Organizer accounts of the contributions, joined under their own alias (users is the players' accounts).
    ORGANIZERS = <<~SQL.squish
      LEFT JOIN event_organizers organizers ON organizers.id = ranking_contributions.event_organizer_id
      LEFT JOIN users organizer_users ON organizer_users.id = organizers.user_id
    SQL
    OPTION_COLUMNS = [
      "ranking_contributions.season", "users.country", "users.team", "ranking_contributions.team",
      "organizers.id", "organizer_users.name", "organizer_users.handle"
    ].map { |column| Arel.sql(column) }.freeze

    # Best first; the id last, so two players with the same name and numbers keep their places.
    def self.elo_order(provisional, rating, name, id) = [provisional ? 1 : 0, -rating, name, id]
    def self.points_order(points, wins, top_cuts, name, id) = [-points, -wins, -top_cuts, name, id]

    def initialize(params, admin: false)
      @params = params.to_h.symbolize_keys
      @admin = admin
    end

    # The same board with an event left out of everything but the ratings.
    def without(event_id) = dup.tap { |board| board.left_out = event_id }

    # The latest event of the shown season and format, whatever the other filters (rated: tournaments only).
    def latest_event(rated: false)
      scope = RankingContribution.where(format: filters[:play])
      scope = scope.where(season: rating_season) if rating_season
      scope = tournaments(scope) if rated
      scope.joins(:event).order("events.start_time DESC", "events.id DESC").pick(:event_id)
    end

    # The ids of the listed players, best first, as they stood before the latest event. names: { player id => name } of
    # the players listed now, who hold everybody listed then.
    def points_before(names)
      without(latest_event).point_totals
        .sort_by { |id, *figures| self.class.points_order(*figures, names.fetch(id), id) }.map(&:first)
    end

    # The same before the latest tournament: Rebuild keeps the rating and the games of then.
    def elo_before(names)
      earlier = without(latest_event(rated: true)).rated_ids
      kept = ratings_of(earlier).index_by(&:player_id)
      earlier.sort_by do |id|
        rating, games = kept[id]&.values_at(:previous_rating, :previous_games) || [START, 0]
        self.class.elo_order(games < PROVISIONAL, rating.round, names.fetch(id), id)
      end
    end

    # The teams, best first, before the latest event.
    def teams_before = without(latest_event).teams_board.map(&:team)

    def filters
      @filters ||= {
        season: season, country: pick(:country, countries), organizer: organizer&.last,
        event_organizer_id: organizer&.first, play: play, team: pick(:team, teams), q: query
      }
    end

    # The formats to choose from, cEDH first: those with leaderboards and the one on show.
    def plays = @plays ||= Event::PLAYS & (open_plays | [play])

    # The format on show has no leaderboards for anybody but admins.
    def hidden? = open_plays.exclude?(filters[:play])

    def default_play? = filters[:play] == DEFAULT_PLAY

    # The current year (D3, always offered, even before it has data), then the other years with contributions,
    # newest first.
    def seasons = @seasons ||= ([default_season] + options[:seasons]).uniq

    def countries = options[:countries]

    def teams = options[:teams]

    # [[name, handle]] of the organizers with contributions, by name.
    def organizers = organizer_options.map { |_, name, handle| [name, handle] }

    def default_season = Date.current.year

    def points
      totals = point_totals
      players = players_by_id(totals.map(&:first))
      sort_points(totals.map { |id, *figures| points_row(players.fetch(id), *figures) })
    end

    def elo
      matching = rated.select(:player_id)
      ratings = ratings_of(matching).index_by(&:player_id)
      sort_elo(players(Player.where(id: matching)).map { |player| elo_row(player, ratings[player.id]) })
    end

    def teams_board
      entries = of_teams.pluck(:team, :player_id, :points, :made_cut, :won)
      members = entries.group_by(&:first).transform_values { |rows| rows.group_by(&:second) }
      members.map { |team, by_player| TeamRow.new(team: team, points: counted(by_player).sum) }
        .sort_by { |row| [-row.points, row.team] }
    end

    # How many players and events the table (elo, points or teams) counts, and the average rating of the shown pool's
    # players with a matching tournament (nil without one).
    def summary(table = "points")
      players, events, average = { "elo" => rated, "teams" => of_teams }.fetch(table, filtered).pick(
        Arel.sql("COUNT(DISTINCT ranking_contributions.player_id)"),
        Arel.sql("COUNT(DISTINCT ranking_contributions.event_id)"), Arel.sql("(#{ratings.to_sql})")
      )
      { players: players, events: events, avg_elo: average&.round }
    end

    # The line at index in rows (one of this board's tables), or nil without one.
    def standing(rows, index)
      return unless index

      position = index + 1
      Standing.new(row: rows[index], position: position, top: (position * 100.0 / rows.size).ceil)
    end

    protected

    # The ids of the players with a matching tournament.
    def rated_ids = rated.distinct.pluck(:player_id)

    # [player id, points, wins, top cuts] of each player.
    def point_totals = filtered.group(:player_id).pluck(*POINTS_COLUMNS)

    attr_writer :left_out

    private

    def season
      return :all if @params[:season].to_s == "all"

      seasons.find { |year| year.to_s == @params[:season].to_s } || default_season
    end

    def tournaments(scope) = scope.where(event_id: Tournament.select(:id))

    def ratings_of(player_ids) = EloRating.where(player_id: player_ids, season: rating_season, play: filters[:play])

    def rating_season = filters[:season] == :all ? nil : filters[:season]

    # The mean season rating (the shown format) of the players with a matching tournament and a rated pod; a subquery
    # of the summary.
    def ratings
      ratings_of(rated.select(:player_id)).select(Arel.sql("AVG(elo_ratings.rating)"))
    end

    def play = pick(:play, @admin ? open_plays | Event::POD_PLAYS : open_plays) || DEFAULT_PLAY

    def open_plays
      FormatCounts.plays(:leaderboards) + (Event.plays_on - Event::POD_PLAYS)
    end

    def pick(key, allowed) = allowed.find { |value| value == @params[key].to_s }

    def query = @params[:q].to_s.strip.presence

    def organizer
      handle = @params[:organizer].to_s
      @organizer ||= organizer_options.find { |_, _, value| value == handle }&.values_at(0, 2)
    end

    # [[id, name, handle]] of the organizers with contributions (and a handle), by name.
    def organizer_options = options[:organizers]

    # Seasons with data (newest first), the countries and teams of the ranked players' current accounts (plus the
    # teams stored on contributions) and the organizers, in one query; only of the formats to choose from.
    def options
      @options ||= option_lists(RankingContribution.where(format: plays).joins(player: :user).joins(ORGANIZERS)
        .distinct.pluck(*OPTION_COLUMNS))
    end

    def option_lists(rows)
      { seasons: rows.map(&:first).uniq.sort.reverse, countries: sorted(rows.map(&:second)),
        teams: sorted(rows.flat_map { |row| row.values_at(2, 3) }),
        organizers: rows.map { |row| row.last(3) }.uniq.select(&:last).sort_by(&:second) }
    end

    def sorted(values) = values.compact_blank.uniq.sort

    # The contributions matching the filters; the team filter and the search match the account (players' tabs) or
    # the team stored on the contribution (Teams tab, where the search is the team name).
    def filtered(team_from: :user) # rubocop:disable Metrics/AbcSize -- one line per filter
      scope = RankingContribution.joins(player: :user).where(format: filters[:play])
      scope = scope.where.not(event_id: @left_out) if @left_out
      scope = scope.where(season: filters[:season]) unless filters[:season] == :all
      scope = scope.where(event_organizer_id: filters[:event_organizer_id]) if filters[:event_organizer_id]
      scope = scope.where(users: { country: filters[:country] }) if filters[:country]
      team_from == :user ? player_filters(scope) : team_filters(scope)
    end

    # What the Elo is made of: the matching contributions of tournaments.
    def rated = tournaments(filtered)

    def of_teams = filtered(team_from: :contribution).where.not(team: [nil, ""])

    def player_filters(scope)
      scope = scope.where(users: { team: filters[:team], visibility: "public" }) if filters[:team]
      return scope unless filters[:q]

      # Teams and handles only of public profiles: hidden ones show neither.
      scope.where("users.name ILIKE :q OR " \
                  "((users.team ILIKE :q OR users.handle ILIKE :q) AND users.visibility = 'public')",
                  q: like(filters[:q]))
    end

    def team_filters(scope)
      scope = scope.where(team: filters[:team]) if filters[:team]
      filters[:q] ? scope.where("ranking_contributions.team ILIKE ?", like(filters[:q])) : scope
    end

    def like(text) = "%#{ActiveRecord::Base.sanitize_sql_like(text)}%"

    def players_by_id(ids) = players(Player.where(id: ids)).index_by(&:id)

    # Players with their accounts in one joined query, then the avatars (attachment, blob, variant records).
    def players(scope)
      scope.eager_load(:user).to_a.tap do |players|
        ActiveRecord::Associations::Preloader.new(records: players.filter_map(&:user), associations: AVATAR).call
      end
    end

    def points_row(player, sum, wins, cuts)
      PointsRow.new(player: player, user: player.user, points: sum, wins: wins, top_cuts: cuts)
    end

    # Established players first (D5), then by rating.
    def sort_elo(rows)
      rows.sort_by { |row| self.class.elo_order(row.provisional, row.rating, row.player.name, row.player.id) }
    end

    def sort_points(rows)
      rows.sort_by do |row|
        self.class.points_order(row.points, row.wins, row.top_cuts, row.player.name, row.player.id)
      end
    end

    # A player without a rated pod has no rating row: 1500, provisional.
    def elo_row(player, rating)
      EloRow.new(player: player, user: player.user, rating: rating ? rating.rating.round : START,
                 provisional: rating.nil? || rating.games < PROVISIONAL)
    end

    # A player's contribution to a team: ranking points + 15 per top cut + 30 per tournament win (D7).
    def contribution(rows)
      rows.sum { |_, _, points, made_cut, won| points + (made_cut ? CUT_BONUS : 0) + (won ? WIN_BONUS : 0) }
    end

    # The five best contributions of the team.
    def counted(by_player) = by_player.values.map { |rows| contribution(rows) }.max(TEAM_SIZE)
  end
end
