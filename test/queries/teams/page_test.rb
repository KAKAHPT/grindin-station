# frozen_string_literal: true

require "test_helper"
require_relative "../../support/team_world"
require_relative "../../support/rankings_fixture"

module Teams
  class PageTest < ActiveSupport::TestCase # rubocop:disable Metrics/ClassLength -- one test per rule
    include TeamWorld
    include RankingsFixture

    setup do
      @organizer = event_organizers(:standard_organizer)
      @ines = community_player("Inês Duarte", elo: 1612)
      @rui = community_player("Rui Tavares", elo: 1571)
      @marta = community_player("Marta Reis")
      @team = team_of(@ines, @rui, @marta)
    end

    teardown { Features.settings = nil }

    # Players

    test "the captain first, then by who came first, each with their Elo once they have a rated game" do
      rated(@ines, @rui)
      members = page.members
      assert_equal [@ines, @rui, @marta].map(&:user), members.map(&:user)
      assert_equal [true, false, false], members.map(&:captain)
      assert_equal [1612, 1571, nil], members.map(&:elo)
      assert_equal @ines.user.handle, members.first.handle
      assert members.all?(&:named?)
    end

    test "a rating without a game is no Elo; with the rankings off nobody has one" do
      assert_equal [nil, nil, nil], page.members.map(&:elo)
      rated(@ines)
      Features.settings = Features.settings.merge(rankings: false)
      assert_equal [nil, nil, nil], page.members.map(&:elo)
    end

    test "a hidden player is a face with nothing about them, except to the team" do
      rated(@rui)
      @rui.user.update!(visibility: "private")
      hidden = page.members.second
      assert_equal [nil, nil, false, nil], [hidden.user, hidden.handle, hidden.captain, hidden.elo]
      assert_not hidden.named?

      assert page(community_player("Somebody").user).members.second.user.nil?
      seen = page(@marta.user).members.second
      assert_equal [@rui.user, nil, 1571], [seen.user, seen.handle, seen.elo], "named, with no profile to open"
      assert_equal @rui.user.handle, page(@rui.user).members.second.handle
    end

    test "a hidden captain is not told apart" do
      @ines.user.update!(visibility: "private")
      assert_equal [false, false, false], page.members.map(&:captain)
      assert page(@rui.user).members.first.captain
    end

    test "a profile for the players of their events is named to them only" do
      @rui.user.update!(visibility: "participants")
      other = community_player("Other")
      played([@rui, other])
      assert page(other.user).members.second.named?
      assert_not page(community_player("Stranger").user).members.second.named?
      assert_not page.members.second.named?
    end

    test "who was invited or asks to join is no player of the team yet" do
      waiting = community_player("Waiting")
      @team.memberships.create!(user: waiting.user, status: "requested")
      played([waiting, "Guest"])
      assert_equal 3, page.members.size
      assert_nil page.figures
      @rui.user.update!(visibility: "private")
      assert_not page(waiting.user).members.second.named?
    end

    # Figures

    test "the figures add up everybody's tournaments, each tournament once" do
      through_the_cut(played([@ines, "a", @rui, "b", @marta], top_cut_size: 4), @ines, @rui)
      through_the_cut(played(["a", "b", "c", "d", @ines], top_cut_size: 10), @ines)
      figures = page.figures
      assert_equal 2, figures.tournaments
      assert_equal [1, 2, 3], [figures.wins, figures.finals, figures.top_cuts]
      assert_equal 75, figures.conversion, "three of four entries"
      assert_nil figures.win_rate
    end

    test "the win rate is games won over games" do
      game([@ines, @rui, @marta], winner: @ines)
      assert_equal 33, page.figures.win_rate
    end

    test "the average Elo is of who has a rated game, and there is none with the rankings off" do
      played([@ines, @rui])
      assert_nil page.figures.average_elo
      rated(@ines, @rui)
      assert_equal 1592, page.figures.average_elo
      Features.settings = Features.settings.merge(rankings: false)
      assert_nil page.figures.average_elo
    end

    test "the average Elo is of the Elos the viewer sees: it gives no hidden player's away" do
      rated(@ines, @rui)
      played([@ines, @rui])
      @rui.user.update!(visibility: "private")
      assert_equal 1612, page.figures.average_elo
      assert_equal 1592, page(@marta.user).figures.average_elo
      @ines.user.update!(visibility: "private")
      played([@marta])
      assert_nil page.figures.average_elo
    end

    test "tournaments from before joining count; leagues, unfinished and off the site ones do not" do
      played([@ines], on: "2020-02-01")
      played([@ines], hidden_by_admin: true)
      open_event.event_participants.create!(player: @ines, accepted_terms: true)
      league = LeagueBuilder.build(players: 0, organizer: @organizer, state: :finished)
      entry(league, @ines, final_position: 1)
      assert_equal 1, page.figures.tournaments
      assert_equal 1, page.results.size
    end

    test "a hidden player and one with no results shown still count in the figures" do
      @rui.user.update!(visibility: "private")
      @marta.user.update!(show_results: false)
      played([@rui, "a"])
      played([@marta, "a"])
      played(["a", @ines])
      assert_equal [3, 2], [page.figures.tournaments, page.figures.wins]
      assert_equal([@ines.user], page.results.map { |line| line.member.user })
    end

    test "no totals made only of who hides their profile or their results" do
      name_in_rankings(@rui, 2026, played([@rui, "a"], on: "2026-12-20"))
      @rui.user.update!(show_results: false)
      [nil, @ines.user, @rui.user].each { |viewer| assert_kept_private page(viewer) }

      @rui.user.update!(show_results: true, visibility: "private")
      assert_kept_private page
      assert_equal 1, page(@ines.user).figures.tournaments
    end

    test "when nobody shows their results there are no figures, rank, results nor commanders, for anybody" do
      name_in_rankings(@ines, 2026, played([@ines, "a"], on: "2026-12-20"))
      @team.members.each { |user| user.update!(show_results: false) }
      [nil, @ines.user].each { |viewer| assert_kept_private page(viewer) }
    end

    # Rank

    test "the line in the Teams Rank is of the newest season with points" do
      build_rankings_world
      team = Team.create!(name: "Porto Grinders", owner: @ana)
      team.memberships.create!(user: @ana, status: "accepted")
      board = Rankings::Board.new({ season: @this_year }).teams_board
      rank = Page.new(team).rank
      assert_equal [1, @this_year, board.first.points], rank.to_h.values
      assert_equal "Porto Grinders", board.first.team

      RankingContribution.where(season: @this_year, team: "Porto Grinders").update_all(points: 0) # rubocop:disable Rails/SkipsModelValidations
      assert_equal @last_year, Page.new(team).rank.season
      Features.settings = Features.settings.merge(rankings: false)
      assert_nil Page.new(team).rank
    end

    test "a team with no points has no rank" do
      played([@ines])
      assert_nil page.rank
    end

    # Next events

    test "what the players are in and is not over, soonest first, with who goes" do
      later = coming("Later", 20, @rui)
      sooner = coming("Sooner", 10, @marta, @ines)
      playing = coming("Playing", -1, @rui, state: "swiss")
      events = page.next_events
      assert_equal [playing, sooner, later], events.map(&:event)
      assert_equal([[@rui], [@ines, @marta], [@rui]].map { |players| players.map(&:user) },
                   events.map { |coming| coming.who.map(&:user) })
    end

    test "not a draft, a canceled, an unlisted, a finished one nor one off the site" do
      coming("Draft", 5, @ines, state: "draft")
      coming("Canceled", 5, @ines, state: "canceled")
      coming("Finished", -5, @ines, state: "finished")
      coming("Unlisted", 5, @ines, unlisted: true)
      coming("Off", 5, @ines, hidden_by_admin: true)
      assert_empty page.next_events
      coming("Kept", 5, @ines)
      @organizer.update!(suspended_at: Time.current)
      assert_empty page.next_events
    end

    test "not for who waits for a place, dropped or may not be seen" do
      event = coming("Cup", 5, @ines, @rui, @marta)
      entry_of(event, @ines).update_columns(waitlisted: true) # rubocop:disable Rails/SkipsModelValidations
      entry_of(event, @rui).update_columns(dropped: true) # rubocop:disable Rails/SkipsModelValidations
      assert_equal [@marta.user], page.next_events.sole.who.map(&:user)
      @marta.user.update!(visibility: "private")
      assert_empty page.next_events
      assert_equal [@marta.user], page(@ines.user).next_events.sole.who.map(&:user)
    end

    test "leagues only while their module is on" do
      league = LeagueBuilder.build(players: 0, organizer: @organizer, state: :play)
      entry(league, @ines)
      assert_equal [league], page.next_events.map(&:event)
      Features.settings = Features.settings.merge(leagues: false)
      assert_empty page.next_events
    end

    # Results

    test "a line per player and tournament, the newest first, then the best place" do
      old = played([@ines, @rui], on: "2026-12-01")
      new = played(["a", @marta, "b", @ines], on: "2026-12-20")
      lines = page.results
      assert_equal([[@marta, new, 2, 4], [@ines, new, 4, 4], [@ines, old, 1, 2], [@rui, old, 2, 2]],
                   lines.map { |line| [line.member.user.player, line.event, line.place, line.players] })
      assert_not page.older_results?
    end

    test "twenty lines at most, and none for who ended without a place" do
      21.times { |day| played([@ines], on: "2026-11-#{format('%02d', day + 1)}") }
      left = played([@rui], on: "2026-12-20")
      entry_of(left, @rui).update_columns(final_position: nil) # rubocop:disable Rails/SkipsModelValidations
      assert_equal 20, page.results.size
      assert page.older_results?
      assert_equal [@ines.user], page.results.map { |line| line.member.user }.uniq
    end

    test "who keeps their results off is in them only for themself" do
      played([@rui, @ines])
      @rui.user.update!(show_results: false)
      assert_equal([@ines.user], page.results.map { |line| line.member.user })
      assert_equal [@ines.user], page(@marta.user).results.map { |line| line.member.user }, "nor for the team"
      assert_equal([@rui, @ines].map(&:user), page(@rui.user).results.map { |line| line.member.user })
    end

    # Commanders

    test "the three most played, a pair in either order, once per tournament" do
      with_commanders({ @ines => "Kinnan", @rui => "Kinnan" }, on: "2026-12-01")
      with_commanders({ @ines => "Kraum / Tymna", @rui => "Atraxa", @marta => "Zur" }, on: "2026-12-02")
      with_commanders({ @ines => "Tymna / Kraum", @marta => "Atraxa" }, on: "2026-12-03")
      assert_equal([["Atraxa", 2], ["Tymna / Kraum", 2], ["Kinnan", 1]],
                   page.commanders.map { |commander| [commander.name, commander.tournaments] })
    end

    test "commanders only of who may be named and shows results" do
      with_commanders({ @ines => "Kinnan", @rui => "Zur", @marta => "Atraxa" }, on: "2026-12-01")
      @rui.user.update!(visibility: "private")
      @marta.user.update!(show_results: false)
      assert_equal ["Kinnan"], page.commanders.map(&:name)
      assert_equal %w[Kinnan Zur], page(@ines.user).commanders.map(&:name)
    end

    test "a commander carries its card art once there is one" do
      with_commanders({ @ines => "Kinnan", @rui => "Zur" }, on: "2026-12-01")
      art = CommanderArt.create!(name_key: "kinnan", card_names: ["Kinnan"], artists: ["A"], colors: [],
                                 art_urls: ["https://cards.scryfall.io/a.jpg"], looked_up_at: Time.current)
      assert_equal [art, nil], page.commanders.map(&:art)
    end

    # The page

    test "a new team is empty; an event to come or a result is something" do
      assert page.empty?
      coming("Cup", 5, @ines)
      assert_not page.empty?
      Event.find_by!(name: "Cup").destroy!
      played([@rui])
      assert_not page.empty?
    end

    test "an account without a player breaks nothing" do
      @marta.update!(user: nil)
      played([@ines])
      assert_equal 3, page.members.size
      assert_equal 1, page(@marta.user).results.size
    end

    test "the number of queries does not grow with the players nor the events" do
      small = team_of(community_player("Alone"), name: "Small")
      fill(small.members.map(&:player), 1)
      read(Page.new(small)) # the switches are read once per request
      one = queries_of { read(Page.new(Team.find(small.id))) }
      rated(@ines, @rui)
      fill([@ines, @rui, @marta], 4)
      assert_equal one, queries_of { read(page) } # rubocop:disable Lint/AmbiguousBlockAssociation
    end

    private

    def page(viewer = nil) = Page.new(Team.find(@team.id), viewer && User.find(viewer.id))

    def assert_kept_private(page)
      assert page.results_private?
      assert_nil page.figures
      assert_nil page.rank
      assert_empty page.results
      assert_empty page.commanders
    end

    def read(page)
      [page.members, page.figures, page.rank, page.next_events, page.results, page.commanders, page.empty?]
    end

    # Each of them in so many events to come and finished, with a commander, in the rankings.
    def fill(players, times)
      times.times do |i|
        coming("Cup #{i} #{players.size}", 5 + i, *players)
        names = players.index_with { |player| "Commander #{player.id.first(4)} #{i}" }
        event = with_commanders(names, on: "2026-12-0#{i + 1}")
        players.each { |player| name_in_rankings(player, 2020 + i, event) }
      end
    end

    def rated(*players)
      EloRating.where(player: players).update_all(games: 12) # rubocop:disable Rails/SkipsModelValidations
    end

    def name_in_rankings(player, season, event)
      RankingContribution.create!(player: player, event: event, season: season, format: "multiplayer", field: 4,
                                  team: player.user.reload.team, points: 3)
    end

    # One pod of a finished tournament, played.
    def game(players, winner:)
      rankings_event(players.map(&:user), winner: winner.user, organizer: @organizer, year: 2026)
    end

    def coming(name, days, *players, state: "registration_open", **columns)
      event = open_event(name)
      players.each { |player| event.event_participants.create!(player: player, accepted_terms: true) }
      start = days.days.from_now
      event.update_columns(state: state, start_time: start, end_time: start + 8.hours, **columns) # rubocop:disable Rails/SkipsModelValidations
      event
    end

    def entry_of(event, player) = event.event_participants.find_by!(player: player)

    def with_commanders(names, on:)
      event = played(names.keys, on: on)
      names.each { |player, name| entry_of(event, player).update_columns(commander: name) } # rubocop:disable Rails/SkipsModelValidations
      event
    end
  end
end
