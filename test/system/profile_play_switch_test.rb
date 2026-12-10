# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-10 (option A of three): a Tournaments · Leagues switch at the right end of the profile's filter row.
# Tournaments come first; the band (stats, achievements, months, commanders) and the table follow the one picked.
class ProfilePlaySwitchTest < ApplicationSystemTestCase
  setup do
    @user = User.create!(name: "Rita Grind", handle: "rita", email_address: "rita@example.com", password: "password123")
    finished_tournament("Lisbon Open", Date.new(2026, 10, 10), position: 1)
    finished_tournament("Porto Cup", Date.new(2026, 9, 12), position: 5)
    finished_league("Liga de Inverno", Date.new(2026, 11, 20), position: 2)
  end

  test "tournaments first; Leagues switches the table and the band, Tournaments switches back" do
    visit profile_path("rita")

    assert_selector "[data-profile-kinds] button[data-kind=tournament][aria-pressed=true]"
    assert_selector "tr[data-event]", count: 2
    assert_no_selector "tr[data-event]", text: "Liga de Inverno"
    assert_selector "[data-stat=events]", text: "2"
    assert_selector "[data-ach=wins]", text: "1"
    assert_selector "[data-count]", text: "2 of 2 events"

    find("[data-profile-kinds] button[data-kind=league]").click

    assert_selector "[data-profile-kinds] button[data-kind=league][aria-pressed=true]"
    assert_selector "tr[data-event]", count: 1
    assert_selector "tr[data-event]", text: "Liga de Inverno"
    assert_selector "[data-stat=events]", text: "1"
    assert_selector "[data-ach=wins]", text: "0"
    assert_selector "[data-ach=top4]", text: "1"
    assert_selector "[data-count]", text: "1 of 1 events"

    find("[data-profile-kinds] button[data-kind=tournament]").click
    assert_selector "tr[data-event]", count: 2
    assert_selector "[data-stat=events]", text: "2"
  end

  test "the switch sits at the right end of the filter row, after the count" do
    visit profile_path("rita")
    count = find("[data-count]").evaluate_script("this.getBoundingClientRect().right")
    switch = find("[data-profile-kinds]").evaluate_script("this.getBoundingClientRect().left")
    assert_operator switch, :>=, count
  end

  test "on a phone the filters stay on one line and the switch takes its own, inside the page" do
    use_phone_viewport
    visit profile_path("rita")
    middles =
      %w[[data-profile-tools]>.seg:first-child [data-count] [data-profile-kinds]].map do |selector|
        find(selector).evaluate_script("(r => (r.top + r.bottom) / 2)(this.getBoundingClientRect())")
      end
    assert_in_delta middles[0], middles[1], 2
    assert_operator middles[2], :>, middles[0] + 20
    right = find("[data-profile-kinds]").evaluate_script("this.getBoundingClientRect().right")
    assert_operator right, :<=, page.evaluate_script("document.documentElement.clientWidth")
  end

  private

  def finished_tournament(name, date, position:)
    event = TournamentBuilder.build(players: 3, organizer: event_organizers(:standard_organizer), state: :swiss)
    me = event.event_participants.create!(player: @user.player, accepted_terms: true)
    event.update_columns(name: name, start_time: date.to_time.change(hour: 14), swiss_rounds_count: 1, top_cut_size: 0) # rubocop:disable Rails/SkipsModelValidations
    event.rounds.create!(type: SwissRound, number: 1)
    TournamentBuilder.play_round!(event, winners: { 1 => :draw })
    me.update_columns(final_position: position) # rubocop:disable Rails/SkipsModelValidations
    event.update_column(:state, :finished) # rubocop:disable Rails/SkipsModelValidations
  end

  def finished_league(name, date, position:)
    league = LeagueBuilder.build(players: 3, organizer: event_organizers(:standard_organizer), state: :finished,
                                 name: name, start_time: date.to_time.change(hour: 14))
    me = league.event_participants.create!(player: @user.player, accepted_terms: true)
    me.update_columns(final_position: position) # rubocop:disable Rails/SkipsModelValidations
  end
end
