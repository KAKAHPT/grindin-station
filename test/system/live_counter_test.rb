# frozen_string_literal: true

require "application_system_test_case"

# The live counter (owner, 2026-12-05): opened from My table or My round, four lives in seat order clockwise from
# the top left, the round clock (extra time counts down after it), Call a judge above the logo and the result
# reported from the logo. The lives stay on the device across reloads.
class LiveCounterTest < ApplicationSystemTestCase
  test "a tournament table: lives, clock, extra time, judge and the result from the counter" do # rubocop:disable Metrics/BlockLength
    tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
    tournament.update!(result_confirmation: "none", self_report_enabled: true)
    round = tournament.rounds.create!(type: SwissRound, number: 1)
    round.update!(published: true, started_at: 10.minutes.ago)
    pod = round.pods.order(:number).first
    player = pod.seatings.order(:order).first.event_participant
    user = player.player.user
    user.update!(password: "password123")
    minutes = round.duration.to_i / 60

    use_phone_viewport
    sign_in_as(user)
    visit play_me_path(tournament.slug)
    find("[data-open-clock]").click

    within "dialog.lcx[open]" do
      seats = all("[data-quadrant]").map { |quadrant| quadrant["data-quadrant"].to_i }
      assert_equal [1, 2, 3, 4], seats
      assert_selector "[data-quadrant='1'][data-me]"
      find("[data-quadrant='2'] .lcx-tap-minus").click
      find("[data-quadrant='2'] .lcx-tap-minus").click
      find("[data-quadrant='3'] .lcx-tap-plus").click
      assert_selector "[data-quadrant='2'] .lcx-life", text: "38"
      assert_selector "[data-quadrant='3'] .lcx-life", text: "41"
      assert_selector "[data-counter-clock]", text: /Round 1/i
      assert_selector "[data-counter-clock] .lcx-clock-time", text: /\A(?:#{minutes - 11}|#{minutes - 10}):\d\d\z/
      assert_selector "[data-call-judge]"
    end
    # On a phone the centre turns to face seat 1's side and the quadrants turn to their players.
    assert_not_equal "none", page.evaluate_script("getComputedStyle(document.querySelector('.lcx-center')).transform")

    # A judge gives the table extra time and the page reloads: the counter comes back open with the same lives.
    pod.update!(extra_time: 5)
    visit play_me_path(tournament.slug)
    within "dialog.lcx[open]" do
      assert_selector "[data-quadrant='2'] .lcx-life", text: "38"
      assert_selector "[data-counter-extra]", text: "+5 min"
    end

    # The round is over: the extra time counts down on its own, then time is up.
    round.update!(started_at: (minutes + 2).minutes.ago)
    visit play_me_path(tournament.slug)
    within "dialog.lcx[open] [data-counter-clock]" do
      assert_text(/Extra time/i)
      assert_selector ".lcx-clock-time", text: /\A0[23]:\d\d\z/
      assert_no_selector "[data-counter-extra]"
    end
    round.update!(started_at: (minutes + 6).minutes.ago)
    visit play_me_path(tournament.slug)
    within("dialog.lcx[open] [data-counter-clock]") { assert_text(/Time's up/i) }

    # The sheet's Close the clock closes the counter: My table is underneath, and it stays closed after a reload.
    within "dialog.lcx[open]" do
      find("[data-counter-report]").click
      within(".lcx-sheet") { find("[data-counter-close]").click }
    end
    assert_no_selector "dialog.lcx[open]"
    assert_selector "#my_table [data-table-number]"
    visit play_me_path(tournament.slug)
    assert_no_selector "dialog.lcx[open]"
    find("[data-open-clock]").click

    assert_difference -> { JudgeCall.count }, 1 do
      within("dialog.lcx[open]") { find("[data-call-judge]").click }
      assert_selector "dialog.lcx[open] [data-judge-called]"
    end

    within "dialog.lcx[open]" do
      find("[data-counter-report]").click
      within(".lcx-sheet") { click_button I18n.t("play.i_won") }
    end
    assert_no_selector "dialog.lcx[open]"
    assert_selector "[data-report-status]", text: /finished/i
    assert_predicate pod.reload, :finished?
  end

  test "a league table: the clock starts from the counter and the result is reported from its centre" do # rubocop:disable Metrics/BlockLength
    league = LeagueBuilder.build(players: 4, organizer: users(:organizer_user).event_organizer)
    league.update!(result_confirmation: "none")
    players = league.event_participants.order(:created_at).to_a
    user = User.create!(name: players[0].name, email_address: "counter-#{SecureRandom.hex(4)}@example.com",
                        password: "password123", confirmed_at: Time.current)
    players[0].update!(player: user.player)
    table = Leagues::Tables::Open.call(league: league, participant: players[0])
    players[1..3].each { |participant| Leagues::Tables::Join.call(table: table, participant: participant) }

    use_phone_viewport
    sign_in_as(user)
    visit league_path(league, tab: "mine")
    within("[data-league-counter]") { find("[data-open-clock]").click }

    within "dialog.lcx[open]" do
      assert_selector "[data-quadrant]", count: 4
      # Tables start when they are ready: no time until a player starts the round.
      assert_no_selector ".lcx-clock-time"
      assert_selector "[data-counter-start]"
      find("[data-quadrant='4'] .lcx-tap-minus").click
      assert_no_selector "[data-call-judge]"
      click_button I18n.t("live_counter.start_clock")
    end

    within "dialog.lcx[open]" do
      assert_selector "[data-quadrant='4'] .lcx-life", text: "39"
      assert_no_selector "[data-counter-start]"
      assert_selector "[data-counter-clock] .lcx-clock-time", text: format("%02d:", league.round_minutes - 1)
    end
    assert table.reload.pod.clock_started_at

    within "dialog.lcx[open]" do
      find("[data-counter-report]").click
      accept_confirm { within(".lcx-sheet") { click_button I18n.t("leagues.tables.i_won") } }
    end
    assert_text I18n.t("leagues.tables.notices.reported")
    assert_predicate table.reload.pod, :finished?
  end
end
