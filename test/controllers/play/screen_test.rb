# frozen_string_literal: true

require "test_helper"

module Play
  # The TV screen (/t/:slug/screen): public, live, clock + results + tables.
  class ScreenTest < ActionDispatch::IntegrationTest
    setup do
      @tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
    end

    test "before any round is published it waits, with no tables" do
      get play_screen_path(@tournament.slug)

      assert_response :success
      assert_select "[data-screen-clock]", text: /Waiting for the next round/
      assert_select "article[data-pairing-table]", 0
      assert_select "turbo-cable-stream-source"
      assert_select "meta[name='turbo-refresh-method'][content=morph]"
    end

    test "a running round shows the clock, every table and no result yet; a closed one says so" do
      round = @tournament.rounds.create!(type: SwissRound, number: 1)
      round.update!(published: true, started_at: 5.minutes.ago)

      get play_screen_path(@tournament.slug)
      assert_select "[data-controller=big-timer] [data-screen-clock] [data-big-timer-target=time]"
      assert_select "[data-screen-round]", text: /Round 1/
      assert_select "article[data-pairing-table]", 2
      assert_select "[data-screen-latest]", 0

      TournamentBuilder.play_round!(@tournament, winners: { 1 => 0, 2 => :draw })
      get play_screen_path(@tournament.slug)
      assert_select "[data-screen-clock]", text: /Round closed/
      assert_select "[data-screen-progress]", text: %r{2\s*/ 2 tables finished}
    end

    test "time up: the time counts up and Overtime stands in the place of Time left" do
      round = @tournament.rounds.create!(type: SwissRound, number: 1)
      round.update!(published: true, started_at: (@tournament.round_minutes + 2).minutes.ago)

      get play_screen_path(@tournament.slug)
      assert_select "[data-screen-clock]", text: /\A\s*02:0\d\s*\z/
      assert_select "[data-screen-clock-word]", text: "Overtime"
      assert_select "[data-screen]", text: /Time left/, count: 0
    end

    test "with Hide finished on, only the tables still playing are drawn; the results stay on the left" do
      round = @tournament.rounds.create!(type: SwissRound, number: 1)
      round.update!(published: true, started_at: 5.minutes.ago)
      first, last = round.pods.order(:number).to_a
      Results::Apply.call(pod: first, type: "Win", winner: first.event_participants.first)

      get play_screen_path(@tournament.slug)
      assert_select "article[data-pairing-table]", 2

      @tournament.update!(hide_finished_tables: true)
      get play_screen_path(@tournament.slug)
      assert_select "article[data-pairing-table]", 1
      assert_select "article[data-pod-number='#{last.number}']"
      assert_select "[data-screen-latest]", text: /Table #{first.number}.*#{first.event_participants.first.name}/m
      assert_select "[data-screen-progress]", text: %r{1\s*/ 2 tables finished}

      last.update!(disputed: true)
      Results::Apply.call(pod: last, type: "Draw")
      get play_screen_path(@tournament.slug)
      assert_select "article[data-pod-number='#{last.number}']" # a disputed result is not the end of it

      last.reload.clear_report_state!
      get play_screen_path(@tournament.slug)
      assert_select "article[data-pairing-table]", 0
      assert_select "[data-screen-all-finished]", text: "All tables have finished."

      round.reload.close!
      get play_screen_path(@tournament.slug)
      assert_select "article[data-pairing-table]", 2
      assert_select "[data-screen-all-finished]", 0
    end

    test "with it on, every earlier result is on the left" do
      event = TournamentBuilder.build(players: 32, organizer: event_organizers(:standard_organizer))
      round = event.rounds.create!(type: SwissRound, number: 1)
      round.update!(published: true, started_at: 5.minutes.ago)
      round.pods.order(:number).first(8).each do |pod|
        Results::Apply.call(pod: pod, type: "Win", winner: pod.event_participants.first)
      end
      get play_screen_path(event.slug)
      assert_select "[data-screen-results] li", 5

      event.update!(hide_finished_tables: true)
      get play_screen_path(event.slug)
      assert_select "[data-screen-results] li", 7
    end

    test "a draft event has no screen for visitors" do
      @tournament.update_columns(state: Tournament.states[:draft]) # rubocop:disable Rails/SkipsModelValidations

      get play_screen_path(@tournament.slug)
      assert_response :not_found
    end
  end
end
