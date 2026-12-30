# frozen_string_literal: true

require "test_helper"
require_relative "../../support/rankings_fixture"

module Rankings
  # Players in PT/ES, two organizers, three play pools, two teams, two seasons; contributions from Rankings::Rebuild.
  # This year: Ana wins two pods (cEDH PT), Carla beats Diogo at Legacy (Lisboa cEDH); last year: Bruno wins one pod,
  # Diogo beats Carla at Modern.
  class BoardTest < ActiveSupport::TestCase # rubocop:disable Metrics/ClassLength
    include RankingsFixture

    setup { build_rankings_world }

    test "defaults to the current year; points rows ordered by points" do
      board = Board.new({})

      assert_equal @this_year, board.filters[:season]
      assert_equal [@this_year, @last_year], board.seasons
      rows = board.points
      assert_equal("Ana", rows.first.player.name.split.first)
      assert_equal [26, 0, 0, 0], rows.map(&:points)
      ana = rows.first
      assert_equal [2, 2, 0, 0], [ana.events, ana.wins, ana.top_cuts, ana.conversion]
      assert_equal 1, ana.best
      assert_equal @ana, ana.user
      assert_equal 4, rows.size
    end

    test "players without an account are left out of every table and of the counts" do
      player = @ana.player
      player.update_columns(user_id: nil, guest_name: "Convidada") # rubocop:disable Rails/SkipsModelValidations

      board = Board.new({})
      assert_not_includes board.points.map(&:player), player
      assert_not_includes Board.new({}).elo.map(&:player), player
      assert_equal 3, board.points.size
      assert_equal 3, board.summary[:players]
    end

    test "the current year is the default and listed even before it has data" do
      travel_to Time.zone.local(@this_year + 1, 2, 1) do
        board = Board.new({})

        assert_equal @this_year + 1, board.filters[:season]
        assert_equal [@this_year + 1, @this_year, @last_year], board.seasons
        assert_empty board.points
        assert_equal @this_year, Board.new({ season: @this_year.to_s }).filters[:season]
      end
    end

    test "a player entered twice in an event does not multiply the points row" do
      before = Board.new({}).points.find { |row| row.user == @ana }
      entry = EventParticipant.where(player: @ana.player).order(:created_at).first
      # Validations (and the unique index, when present) refuse this now; older data may still hold such duplicates.
      # The index is dropped inside the test transaction, which rolls the DDL back.
      index = "index_event_participants_on_event_id_and_player_id"
      connection = EventParticipant.connection
      connection.remove_index(:event_participants, name: index) if connection.index_name_exists?(:event_participants,
                                                                                                 index)
      entry.event.event_participants.new(player: @ana.player, accepted_terms: true,
                                         final_position: 3).save!(validate: false)

      after = Board.new({}).points.find { |row| row.user == @ana }

      assert_equal before.to_h.except(:player, :user), after.to_h.except(:player, :user)
    end

    test "option lists" do
      board = Board.new({})

      assert_equal %w[ES PT], board.countries
      assert_equal [["Lisboa cEDH", "lisboa-cedh"], ["Tournament Organizer", "organizer-user"]], board.organizers
      assert_equal ["Madrid Mana", "Porto Grinders"], board.teams
    end

    test "the choices come only from formats with leaderboards" do
      rankings_event([@diogo, @ana, @bruno, @carla], winner: @diogo, organizer: new_user("Casual Club", handle: "club")
        .then(&:initialize_organizer), year: @this_year - 3, pods: "casual")
      Rebuild.call

      assert_not_includes Board.new({}).seasons, @this_year - 3
      assert_not_includes Board.new({}).organizers.map(&:last), "club"
      assert_includes Board.new({ play: "casual" }, admin: true).seasons, @this_year - 3
      FormatCounts.set!(:leaderboards, "casual", true)
      assert_includes Board.new({}).organizers.map(&:last), "club"
    end

    test "each filter narrows the points rows" do
      {
        { season: @last_year.to_s } => %w[Bruno],
        { season: "all" } => %w[Ana Bruno],
        { country: "ES" } => %w[Carla Diogo],
        { organizer: "lisboa-cedh", play: "legacy" } => %w[Carla Diogo],
        { organizer: "lisboa-cedh" } => [],
        { play: "legacy" } => %w[Carla Diogo],
        { play: "multiplayer" } => %w[Ana Bruno Carla Diogo],
        { team: "Porto Grinders" } => %w[Ana Bruno],
        { q: "carl" } => %w[Carla]
      }.each do |params, names|
        rows = Board.new(params).points
        assert_equal names, rows.map { |row| row.player.name.split.first }.first(names.size), params.inspect
        assert_equal names.size, rows.size, params.inspect unless params.key?(:season)
      end
    end

    test "unknown values are ignored" do
      board = Board.new({ season: "1999", country: "XX", organizer: "nobody", play: "one_v_one", team: "Nope",
                          q: " " })

      expected = { season: @this_year, country: nil, organizer: nil, event_organizer_id: nil, play: "multiplayer",
                   team: nil,
                   q: nil }
      assert_equal expected, board.filters
      assert_equal 4, board.points.size
    end

    test "the organizer handle becomes the organizer id" do
      board = Board.new({ organizer: "lisboa-cedh" })

      assert_equal @lisboa.id, board.filters[:event_organizer_id]
    end

    test "elo rows keep the season rating whatever the country" do
      all = Board.new({}).elo.index_by(&:player)
      spain = Board.new({ country: "ES" }).elo

      assert_equal 4, all.size
      assert_equal [@carla.player, @diogo.player].to_set, spain.to_set(&:player)
      spain.each do |row|
        assert_equal all.fetch(row.player).rating, row.rating
        assert row.provisional
      end
      assert_operator all.fetch(@ana.player).rating, :>, 1500
      assert_equal all.values.map(&:rating).sort.reverse, all.values.map(&:rating)
    end

    test "a player with contributions but no rated pod shows 1500, no change, provisional" do
      lonely = new_user("Eva Sola", country: "PT")
      event = TournamentBuilder.build(players: 3, organizer: @standard, state: :finished)
      event.event_participants.first.update_columns(player_id: lonely.player.id) # rubocop:disable Rails/SkipsModelValidations
      Rebuild.call

      row = Board.new({}).elo.find { |r| r.player == lonely.player }

      assert_equal [1500, 0, 0, nil, true], [row.rating, row.change, row.games, row.win_pct, row.provisional]
    end

    test "points: a play narrows the contributions to that pool" do
      assert_empty Board.new({ play: "modern" }).points
      rows = Board.new({ play: "modern", season: "all" }).points

      assert_equal(%w[Diogo Carla], rows.map { |row| row.player.name.split.first })
      assert_equal [1, 0], rows.map(&:wins)
    end

    test "every table shows one format: cEDH by default, unknown plays ignored" do
      assert_equal "multiplayer", Board.new({}).filters[:play]
      assert_equal "multiplayer", Board.new({ play: "chess" }).filters[:play]

      carla = Board.new({}).elo.find { |row| row.user == @carla }

      assert_operator carla.rating, :<, 1500 # two pods lost to Ana
      assert_equal 2, carla.games
    end

    test "each play pool has its own ratings" do
      legacy = Board.new({ play: "legacy" }).elo
      modern = Board.new({ play: "modern", season: "all" }).elo

      assert_equal([[@carla, 1516, 1], [@diogo, 1484, 1]], legacy.map { |row| [row.user, row.rating, row.games] })
      assert_equal([[@diogo, 1516, 1], [@carla, 1484, 1]], modern.map { |row| [row.user, row.rating, row.games] })
      assert_empty Board.new({ play: "modern" }).elo
    end

    test "the leaderboard summary counts the listed rows" do
      board = Board.new({ play: "legacy" })

      assert_equal board.elo.size, board.summary[:players]
      assert_equal({ players: 2, events: 1 }, board.summary.slice(:players, :events))
    end

    test "casual and bracket games never touch cEDH, whoever wins them" do
      cedh = Board.new({}).elo.to_h { |row| [row.user, row.rating] }
      3.times do
        rankings_event([@diogo, @ana, @bruno, @carla], winner: @diogo, organizer: @standard, year: @this_year,
                                                       pods: "casual")
      end
      Rebuild.call

      assert_equal(cedh, Board.new({}).elo.to_h { |row| [row.user, row.rating] })
      assert_equal 26, Board.new({}).points.first.points
      FormatCounts.set!(:leaderboards, "casual", true)
      casual = Board.new({ play: "casual" })
      assert_equal @diogo, casual.elo.first.user
      assert_equal @diogo, casual.points.first.user
      assert_equal 3, casual.elo.first.games
    end

    test "a format without leaderboards cannot be asked for, except by an admin" do
      assert_equal "multiplayer", Board.new({ play: "casual" }).filters[:play]
      assert_not_includes Board.new({}).plays, "casual"

      hidden = Board.new({ play: "casual" }, admin: true)
      assert_equal "casual", hidden.filters[:play]
      assert_predicate hidden, :hidden?
      assert_includes hidden.plays, "casual"
      assert_not_includes Board.new({}, admin: true).plays, "casual"

      FormatCounts.set!(:leaderboards, "casual", true)
      assert_equal "casual", Board.new({ play: "casual" }).filters[:play]
      assert_not_predicate Board.new({ play: "casual" }), :hidden?
    end

    test "teams: the five best contributions count" do
      board = Board.new({ season: "all" })
      porto = board.teams_board.find { |row| row.team == "Porto Grinders" }

      # Ana 26 + 2 wins × 30 = 86; Bruno 13 + 30 = 43.
      assert_equal BigDecimal("129"), porto.points
      assert_equal [2, 6, 3, 0], [porto.players, porto.events, porto.wins, porto.top_cuts]
    end

    test "teams with six players drop the sixth" do
      event = events(:finished_tournament)
      users = (1..6).map { |i| new_user("Six #{i}", team: "Six Pack") }
      users.each_with_index do |user, i|
        RankingContribution.create!(player: user.player, event: event, season: @this_year, team: "Six Pack", field: 6,
                                    format: "multiplayer", points: (i + 1) * 10, made_cut: i == 5, won: i == 4)
      end

      row = Board.new({}).teams_board.find { |r| r.team == "Six Pack" }

      # 60 + 15 (cut), 50 + 30 (won), 40, 30, 20; the 10 is dropped.
      assert_equal BigDecimal("245"), row.points
      assert_equal [6, 1, 1], [row.players, row.wins, row.top_cuts]
      assert_equal 1500, row.avg_rating
    end

    test "summary counts the matching players and events" do
      assert_equal({ players: 4, events: 2 }, Board.new({}).summary.slice(:players, :events))
      assert_equal({ players: 2, events: 1 }, Board.new({ play: "legacy" }).summary.slice(:players, :events))
    end

    test "summary averages the listed players' ratings" do
      # Every pod is zero-sum and everyone starts at 1500, so the four average 1500; Portugal is Ana and Bruno only.
      assert_equal 1500, Board.new({}).summary[:avg_elo]
      portugal = EloRating.where(season: @this_year, play: "multiplayer", player: [@ana.player, @bruno.player])
      assert_equal portugal.average(:rating).round, Board.new({ country: "PT" }).summary[:avg_elo]
    end

    test "standing: the viewer's place, out of how many, and the top share" do
      board = Board.new({})
      mine = board.standing(@ana.player, board.points)

      assert_equal [1, 4, 25], [mine.position, mine.total, mine.top]
      assert_equal @ana.player, mine.row.player
      assert_nil board.standing(new_user("Nobody").player, board.points)
    end

    test "leagues count for the points and never for the Elo, its players or its averages" do
      league = rankings_event([@ana, new_user("Lia League"), @bruno, @carla], winner: @ana, organizer: @lisboa,
                                                                              year: @this_year)
      league.update_columns(type: "League") # rubocop:disable Rails/SkipsModelValidations
      Rebuild.call
      board = Board.new({})

      assert_equal [5, 4], [board.points.size, board.elo.size]
      assert_equal [5, 3], board.summary.values_at(:players, :events)
      assert_equal [4, 2], board.summary(rated: true).values_at(:players, :events)
      assert_equal 1500, board.summary(rated: true)[:avg_elo]
      assert_equal [2, 0, 0], elo_record(board, @ana)
      only_leagues = Board.new({ organizer: "lisboa-cedh" })
      assert_empty only_leagues.elo
      assert_equal({ players: 0, events: 0, avg_elo: nil }, only_leagues.summary(rated: true))
    end

    # The games behind the figure: never a cut's nor a bye; a penalty is a loss.
    test "a player's record in the shown season and format" do
      event = RankingContribution.find_by!(player: @ana.player, season: @this_year).event
      mine = event.event_participants.find_by!(player: @ana.player)
      other = event.event_participants.find_by!(player: @bruno.player)
      play_extra_round(event, { mine => Draw, other => Draw })
      play_extra_round(event, { mine => Penalty, other => Win })
      play_extra_round(event, { mine => Advance })
      play_extra_round(event, { mine => Loss, other => Win }, type: SingleEliminationRound)
      Rebuild.call
      board = Board.new({})

      assert_equal [2, 1, 1], board.record(board.elo.first).to_a
      assert_equal [0, 1, 0], elo_record(Board.new({ season: @last_year }), @ana)
      assert_equal [1, 0, 0], elo_record(Board.new({ play: "legacy" }), @carla)
    end

    # A draw against a penalised opponent counts as a game won in the rating, and so in the record.
    test "the record never says otherwise than the games won beside it" do
      event = RankingContribution.find_by!(player: @carla.player, season: @this_year, format: "legacy").event
      mine, other = [@carla, @diogo].map { |user| event.event_participants.find_by!(player: user.player) }
      play_extra_round(event, { mine => Draw, other => Penalty })
      Rebuild.call
      board = Board.new({ play: "legacy" })
      row = board.elo.find { |listed| listed.user == @carla }

      assert_equal [2, 100], [row.games, row.win_pct]
      assert_equal [2, 0, 0], board.record(row).to_a
      assert_equal [0, 2, 0], elo_record(board, @diogo)
    end

    private

    def elo_record(board, user) = board.record(board.elo.find { |row| row.user == user }).to_a

    # A closed round (its tables come with it) and the results of the entries given.
    def play_extra_round(event, results, type: SwissRound)
      number = event.rounds.maximum(:number) + 1
      round = event.rounds.create!(type: SwissRound, number: number, published: true)
      results.each { |entry, result| result.create!(round: round, event_participant: entry) }
      round.update_columns(type: type.name, finished_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
    end
  end
end
