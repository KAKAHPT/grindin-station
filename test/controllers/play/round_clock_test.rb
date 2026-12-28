# frozen_string_literal: true

require "test_helper"

module Play
  # The round's time left, only the time (owner, 2026-12-13): on a computer in the banner, above My table, on every
  # page of the tournament; on a phone on My table and beside the player search (pairings and standings).
  class RoundClockTest < ActionDispatch::IntegrationTest
    setup do
      @tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
      @round = @tournament.rounds.create!(type: SwissRound, number: 1)
      @round.update!(published: true, started_at: 10.minutes.ago)
      @me = @round.pods.order(:number).first.event_participants.first
    end

    test "the banner shows only the time on every page, above My table, while the round runs" do
      sign_in(@me)
      [play_event_path(@tournament.slug), play_pairings_path(@tournament.slug),
       play_standings_path(@tournament.slug), play_me_path(@tournament.slug)].each do |path|
        get path
        assert_select "[data-play-header-nav] [data-banner-clock]", 1, path do
          assert_select "[data-round-clock=banner][data-controller=round-timer][data-round-timer-started-at-value]",
                        text: /\A\s*\d\d:\d\d\s*\z/
        end
      end
      get play_pairings_path(@tournament.slug)
      assert_select "[data-banner-clock] [data-round-clock=banner] + a[href=?]", play_me_path(@tournament.slug)
    end

    test "a visitor sees the banner's time too" do
      get play_event_path(@tournament.slug)
      assert_select "[data-banner-clock] [data-round-clock=banner]", 1
    end

    test "on the pairings the time sits beside the player search; the old line is gone" do
      get play_pairings_path(@tournament.slug)
      assert_select "[data-time-left]", 0
      assert_select "[data-search-clock]:has(#pairings-search) > [data-round-clock=search].sm\\:hidden",
                    text: /\A\s*\d\d:\d\d\s*\z/
    end

    test "on the standings the time sits beside the player search" do
      get play_standings_path(@tournament.slug)
      assert_select "[data-standings-search] > [data-round-clock=search].sm\\:hidden", text: /\A\s*\d\d:\d\d\s*\z/
    end

    test "My table shows the round and the time, without the word left, on phones only" do
      sign_in(@me)
      get play_me_path(@tournament.slug)
      assert_select "#my_table [data-time-left].sm\\:hidden [data-controller=round-timer].mt-clock", 1
      assert_select "#my_table [data-time-left]", text: /\A\s*·\s*\d\d:\d\d\s*\z/
    end

    test "time up: Overtime counts up on every clock, and My table's extra time comes first" do
      @round.update!(started_at: (@tournament.round_minutes + 2).minutes.ago)
      sign_in(@me)
      get play_pairings_path(@tournament.slug)
      assert_select "[data-round-clock]", text: /\A\s*Overtime 02:0\d\s*\z/, count: 2

      @round.pods.order(:number).first.update!(extra_time: 5)
      get play_me_path(@tournament.slug)
      assert_select "#my_table .mt-clock .clk-extra", text: /\AExtra time 0[23]:\d\d\z/
      assert_select "[data-round-clock=banner] .clk-extra", text: /\AExtra time 0[23]:\d\d\z/
      get play_pairings_path(@tournament.slug)
      assert_select "[data-round-clock=banner] .clk-over", 1
    end

    test "no time before the round starts or once it is closed" do
      @round.update!(started_at: nil)
      get play_pairings_path(@tournament.slug)
      assert_select "[data-round-clock]", 0

      @round.update!(started_at: 1.hour.ago, finished_at: Time.current)
      get play_standings_path(@tournament.slug)
      assert_select "[data-round-clock]", 0
    end

    private

    def sign_in(participant)
      user = participant.player.user
      user.update!(password: "password123")
      post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
    end
  end
end
