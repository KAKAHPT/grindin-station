# frozen_string_literal: true

require "application_system_test_case"

# The league page as a tournament's (owner, 2026-12-25): on a phone the way in first and the Organizer last, and the
# staff's Manage event near the top; from 1024 px the right column is Registration, Wager, Organizer, Manage event.
class LeaguePageOrderTest < ApplicationSystemTestCase
  PARTS = { registration: "[data-league-registration]", manage: "[data-manage-event]", about: "[data-about]",
            wager: "[data-league-wager]", rounds: "[data-league-rounds]", standings: "[data-league-standings]",
            organizer: "[data-event-organizer-card]" }.freeze

  setup do
    @organizer = event_organizers(:standard_organizer)
    sign_in_as(users(:organizer_user))
  end

  test "a phone shows staff the way in, Manage event, About, the wager and the Organizer last" do
    league = LeagueBuilder.build(players: 4, organizer: @organizer, state: :registration_open)
    use_phone_viewport
    visit league_path(league.slug, tab: "about")
    assert_equal %i[registration manage about wager organizer], seen

    desktop
    visit league_path(league.slug, tab: "about")
    assert_equal %i[registration wager organizer manage], seen - [:about]
  end

  test "a league whose tables the organizer makes keeps the Organizer last on a phone, the standings before it" do
    league = LeagueBuilder.build(players: 4, organizer: @organizer)
    league.update!(play_mode: "pickup")
    league.rounds.create!(type: LeagueGameRound, number: 1)
    use_phone_viewport
    visit league_path(league.slug)
    assert_equal %i[manage about wager rounds standings organizer], seen

    desktop
    visit league_path(league.slug)
    assert_equal :standings, seen.last
    assert_in_delta box("[data-league-top]", "width"), box("[data-league-standings]", "width"), 1, "from side to side"
  end

  private

  def desktop
    page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
    page.driver.browser.manage.window.resize_to(1280, 900)
  end

  def seen
    assert_selector "[data-about]"
    shown = PARTS.select { |_, part| page.has_selector?(part, wait: 0) }
    shown.sort_by { |_, part| box(part, "top") }.map(&:first)
  end

  def box(part, side) = find(part).evaluate_script("this.getBoundingClientRect()[arguments[0]]", side)
end
