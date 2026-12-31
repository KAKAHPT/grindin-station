# frozen_string_literal: true

require "test_helper"

module Organizers
  # Whose players an organizer's community is, and what their page may say of each.
  class CommunityTest < ActiveSupport::TestCase # rubocop:disable Metrics/ClassLength
    include CommunityWorld
    include Collaborators

    setup do
      travel_to Time.zone.local(2026, 12, 31, 12)
      @organizer = other_organizer
      @rita = community_player("Rita", country: "PT", elo: 1648.4)
      @duarte = community_player("Duarte", country: "ES", elo: 1531)
    end

    def community = Community.new(@organizer)
    def names = community.members.map(&:name)
    def member(player) = community.members.find { |row| row.player_id == player.id }

    test "the players of their finished tournaments, those organized together included" do
      played([@rita])
      together = played([@duarte], organizer: event_organizers(:standard_organizer))
      asked = played([community_player("Asked")], organizer: event_organizers(:standard_organizer))
      EventCollaboration.create!(event: together, event_organizer: @organizer, state: "accepted")
      EventCollaboration.create!(event: asked, event_organizer: @organizer, state: "pending")

      assert_equal %w[Duarte Rita], names.sort
    end

    test "tournaments not finished, canceled or a draft do not count; unlisted and off-site ones do" do
      played([@rita], unlisted: true)
      played([@duarte], hidden_by_admin: true)
      %w[draft registration_open swiss single_elimination canceled].each do |state|
        played([community_player("In #{state}")], state: state)
      end

      assert_equal %w[Duarte Rita], names.sort
      assert_equal 2, community.tournaments.size
    end

    test "leagues are left out and every format counts" do
      played([@rita], format: "one_v_one", game_format: "modern")
      played([@duarte], game_format: "casual")
      league = LeagueBuilder.build(players: 4, organizer: @organizer)
      league.update_columns(state: "finished") # rubocop:disable Rails/SkipsModelValidations

      assert_equal %w[Duarte Rita], names.sort
    end

    test "who waited, never came, or was removed is no player; who dropped with a final place is" do
      event = played([@rita])
      entry(event, community_player("Waiting"), waitlisted: true)
      entry(event, community_player("No show"), dropped: true)
      entry(event, community_player("Left early"), dropped: true, final_position: 9)
      entry(event, removed = community_player("Gone"), final_position: 3)
      Accounts::Anonymize.call(user: removed.user)

      assert_equal ["Left early", "Rita"], names.sort
    end

    test "entries without an account are counted, never listed" do
      event = played([@rita, "By hand", "By hand too"])
      entry(event, "Never came", dropped: true)

      assert_equal ["Rita"], names
      assert_equal 2, community.added_by_name
    end

    test "each player's tournaments, first and last day, in the event's own time" do
      played([@rita], on: "2026-03-02")
      late = played([@rita], on: "2026-12-28", time_zone: "America/Los_Angeles")
      late.update_columns(start_time: Time.utc(2026, 12, 29, 3)) # rubocop:disable Rails/SkipsModelValidations
      row = member(@rita)

      assert_equal [2, Date.new(2026, 3, 2), Date.new(2026, 12, 28)], [row.tournaments, row.first_on, row.last_on]
    end

    test "best result: the lowest place, then the bigger field, then the newer" do
      played(["X", @rita, *guests(60)])
      small = played([@rita, *guests(7)], on: "2026-12-01")
      older = played([@rita, *guests(47)], on: "2026-01-10")
      newer = played([@rita, *guests(47)], on: "2026-02-10")
      row = member(@rita)

      assert_equal [1, 48, newer], [row.position, row.field, row.best_event]
      [older, newer].each { |event| event.update_columns(state: "swiss") } # rubocop:disable Rails/SkipsModelValidations
      assert_equal([1, 8, small], member(@rita).then { |best| [best.position, best.field, best.best_event] })
    end

    test "a tournament that ended without places gives no best result" do
      event = played([@rita])
      event.event_participants.update_all(final_position: nil) # rubocop:disable Rails/SkipsModelValidations
      row = member(@rita)

      assert_equal [1, nil, nil, nil], [row.tournaments, row.position, row.field, row.best_event]
    end

    test "a tournament opened again leaves until it ends" do
      event = played([@rita])
      assert_equal ["Rita"], names
      event.update_columns(state: "swiss") # rubocop:disable Rails/SkipsModelValidations

      assert_empty names
    end

    test "regularity: away after six months wins over the rest" do
      dates = %w[2026-12-01 2026-11-01 2026-10-01 2026-09-01 2026-08-01]
      played([@rita], on: dates.last)
      dates.first(4).each { |day| played([@rita, @duarte], on: day) }
      played([first = community_player("First")], on: "2026-06-30")
      away = community_player("Away")
      ["2026-06-29", *dates.map { |day| day.sub("2026", "2025") }].each { |day| played([away], on: day) }

      groups = [@rita, @duarte, first, away].map { |player| member(player).regularity }
      assert_equal %i[regular returning first away], groups
      assert_equal 6, member(away).tournaments
    end

    test "Elo is the all-time cEDH rating, rounded, or nothing" do
      played([@rita, @duarte, unrated = community_player("Unrated")])
      EloRating.create!(player: unrated, season: 2026, rating: 1700)
      EloRating.create!(player: unrated, play: "modern", rating: 1800)

      assert_equal([1648, 1531, nil], [@rita, @duarte, unrated].map { |player| member(player).elo })
    end

    test "a profile the organizer cannot open keeps its name and results and says nothing else" do
      hidden = community_player("Hidden", country: "RO", elo: 1900, visibility: "private")
      played([hidden, @rita])
      row = member(hidden)

      assert_equal ["Hidden", 1, 1], [row.name, row.tournaments, row.position]
      assert_equal [false, nil, nil, nil], [row.visible, row.country, row.elo, row.handle]
      assert_empty community.people([row])
      assert_equal [@rita.user_id], community.people(community.members).keys
    end

    test "visible is the site's own rule, for every visibility, whether the organizer played with them or not" do
      me = @organizer.user.player
      people =
        %w[public participants private].flat_map do |visibility|
          Array.new(2) { |i| community_player("#{visibility} #{i}", visibility: visibility) }
        end
      played(people + [me])
      apart = community_player("Apart", visibility: "participants")
      played([apart])
      @organizer.user.update!(visibility: "private")

      viewer = User.find(@organizer.user_id)
      community.members.each do |row|
        assert_equal User.find(row.user_id).profile_visible_to?(viewer), row.visible, row.name
      end
      assert_equal 8, community.members.size
    end

    test "the head: how many came back, played in 30 days, the average Elo and the countries most come from" do
      twice = community_player("Twice", country: "PT")
      hidden = community_player("Hidden", country: "RO", elo: 3000, visibility: "private")
      played([@rita, twice, hidden, @duarte], on: "2026-12-01")
      played([twice, community_player("Nowhere")], on: "2026-11-30")
      head = community.head

      assert_equal [5, 1, 4], [head.players, head.came_back, head.recent]
      assert_equal 1590, head.average_elo
      assert_equal 2, head.countries
      assert_equal([["PT", 2], ["ES", 1]], head.top_countries.map { |row| [row.code, row.players] })
      assert_in_delta 2 / 3.0, head.top_countries.first.share
    end

    test "the first day: nothing to add up, nothing raised" do
      head = community.head

      assert_not community.any?
      assert_equal [0, 0, 0, nil, 0, []], head.to_h.values
      assert_equal 0, community.added_by_name
      assert_empty community.champions.rows
      assert_empty community.euro_tickets.rows
      assert_nil community.statistics.elo
      assert_empty community.metagame.commanders
    end

    test "only people added by name: no players, and the line that says how many" do
      played(["By hand"])

      assert_not community.any?
      assert_equal 1, community.added_by_name
    end

    test "the page asks the same number of questions for three players as for thirty" do
      mate = community_player("Mate", visibility: "participants")
      event = played([@rita, @duarte, mate, "Guest"], road_ticket_count: 1)
      event.road_tickets.create!(number: 1, event_participant: event.event_participants.find_by!(player: @rita))
      questions # the modules' switches are read once
      few = questions
      8.times do |i|
        players = Array.new(4) { |n| community_player("P#{i}#{n}", visibility: %w[public participants][n % 2]) }
        event = played(players + ["Guest #{i}"], on: "2026-0#{i + 1}-10", road_ticket_count: 2)
        holder = event.event_participants.find_by!(player: players.first)
        event.road_tickets.create!(number: 1, event_participant: holder)
      end

      assert_equal few, questions
    end

    private

    def guests(count) = Array.new(count) { |index| "Guest #{index}" }

    def questions
      count = 0
      counter = ->(*, payload) { count += 1 unless payload[:name].in?(%w[SCHEMA TRANSACTION]) }
      ActiveRecord::Base.uncached do
        ActiveSupport::Notifications.subscribed(counter, "sql.active_record") { read_everything(community) }
      end
      count
    end

    def read_everything(page) # rubocop:disable Metrics/AbcSize -- every part of the page
      page.head
      page.added_by_name
      Community::List.new(page, {}).ids
      page.people(page.members)
      page.champions.rows.map(&:name)
      page.euro_tickets.rows.map { |row| [row.name, row.chooser] }
      page.statistics.then { |figures| [figures.months(24), figures.elo, figures.registration] }
    end
  end
end
