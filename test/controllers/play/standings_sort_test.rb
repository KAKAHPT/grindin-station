# frozen_string_literal: true

require "test_helper"

module Play
  # Owner, 2026-12-07: the standings can be ordered by any column (a click on its header, a second click turns the
  # order round), every row keeping its real place; and a signed-in player sees their own picture, place, win rate
  # and W-L-D at the right end of the search row (computers only, by CSS).
  class StandingsSortTest < ActionDispatch::IntegrationTest
    setup do
      @tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
      @tournament.update_columns(swiss_rounds_count: 2, top_cut_size: 0) # rubocop:disable Rails/SkipsModelValidations
      @round = @tournament.rounds.create!(type: SwissRound, number: 1)
      @round.update!(published: true, started_at: 1.hour.ago)
      TournamentBuilder.play_round!(@tournament, winners: { 1 => 0, 2 => :draw })
      @ranked = Feeds::Standings.ranked(@tournament, EventParticipant.standings_for(@tournament))
    end

    test "each header is a link that orders by its column; rank is the order shown by default" do
      get play_standings_path(@tournament.slug)

      assert_equal @ranked.map(&:name), names
      assert_select "th[aria-sort=ascending] a[data-standings-sort=rank]"
      %w[rank player points win owr].each { |key| assert_select "thead a[data-standings-sort=#{key}]" }
      assert_select "a[data-standings-sort=win][href*='sort=win'][href*='dir=desc']"
      assert_select "a[data-standings-sort=player][href*='sort=player'][href*='dir=asc']"
    end

    test "ordered by win rate the best comes first, and every row keeps its real place" do
      get play_standings_path(@tournament.slug, sort: "win")

      by_win = @ranked.each_with_index.sort_by { |row, place| [-(row.win_rate || -1), place] }
      assert_equal by_win.map { |row, _| row.name }, names
      assert_equal by_win.map { |_, place| (place + 1).to_s }, places
      assert_select "th[aria-sort=descending] a[data-standings-sort=win][href*='dir=asc']"

      get play_standings_path(@tournament.slug, sort: "win", dir: "asc")
      assert_equal @ranked.each_with_index.min_by { |row, place| [row.win_rate || -1, place] }.first.name, names.first
    end

    test "ordered by player the names are alphabetical; an unknown column is ignored" do
      get play_standings_path(@tournament.slug, sort: "player")
      assert_equal @ranked.map(&:name).sort_by { |name| I18n.transliterate(name).downcase }, names

      get play_standings_path(@tournament.slug, sort: "password", dir: "sideways")
      assert_response :success
      assert_equal @ranked.map(&:name), names
    end

    test "the search keeps the chosen order" do
      get play_standings_path(@tournament.slug, sort: "owr", dir: "asc")

      assert_select "[data-standings-search] form input[type=hidden][name=sort][value=owr]"
      assert_select "[data-standings-search] form input[type=hidden][name=dir][value=asc]"
    end

    test "a signed-in player sees their picture, place, win rate and record at the end of the event tabs" do
      me = @ranked[2]
      me.player.user.update!(password: "password123")
      post session_path, params: { session: { email_address: me.player.user.email_address, password: "password123" } }
      get play_standings_path(@tournament.slug)

      assert_select "[data-play-tab-row] [data-standings-me]" do
        assert_select "[data-me-name]", text: me.name
        assert_select "[data-me-place]", text: /#3\s+of 8/
        assert_select "[data-me-record]", text: [me.number_of_wins, me.number_of_losses, me.number_of_draws].join("-")
        assert_select "[data-me-win]"
        assert_select "img, [data-me-initials]", 1
      end
    end

    test "a visitor, and anyone before the first round, sees no such block" do
      get play_standings_path(@tournament.slug)
      assert_select "[data-standings-me]", 0

      me = @ranked.first
      me.player.user.update!(password: "password123")
      post session_path, params: { session: { email_address: me.player.user.email_address, password: "password123" } }
      @tournament.update_columns(state: Tournament.states[:registration_open]) # rubocop:disable Rails/SkipsModelValidations
      get play_standings_path(@tournament.slug)
      assert_select "[data-standings-me]", 0
      assert_select "a[data-standings-sort]", 0
    end

    private

    def names = css_select("tbody tr:not([data-standing-detail]) th:nth-child(2) a").map { |a| a.text.strip }
    def places = css_select("tbody tr:not([data-standing-detail]) th:first-child span").map { |s| s.text.strip }
  end
end
