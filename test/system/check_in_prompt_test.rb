# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-13: the check-in asks at the top of the event as soon as the player opens it, and once checked in
# the "Checked in" chip is the same soft green as "You are registered" and "Decklist submitted".
class CheckInPromptSystemTest < ApplicationSystemTestCase
  setup do
    @tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                          state: :registration_open)
    @tournament.update!(start_time: 2.hours.from_now, end_time: 10.hours.from_now, check_in_opens_hours_before: 3)
    @me = @tournament.event_participants.order(:created_at).first
    @me.player.user.update!(password: "password123")
  end

  def chip_colour(chip)
    page.evaluate_script("getComputedStyle(document.querySelector('[data-you] #{chip} > span')).color")
  end

  test "on a phone the prompt sits at the top, checks the player in, and the chip turns green" do
    use_phone_viewport
    sign_in_as @me.player.user
    visit play_standings_path(@tournament.slug)
    prompt = find("[data-check-in-prompt]")
    assert_operator prompt.rect.y, :<, 140, "the prompt is the first thing under the top bar"
    assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=,
                    page.evaluate_script("document.documentElement.clientWidth")

    within("[data-check-in-prompt]") { click_button I18n.t("play.events.check_in") }
    assert_selector "[data-you] [data-checked-in]"
    assert_no_selector "[data-check-in-prompt]"
    assert_equal chip_colour("[data-you-state]"), chip_colour("[data-checked-in]")
  end

  test "the prompt can be put away for the rest of the visit" do
    sign_in_as @me.player.user
    visit play_event_path(@tournament.slug)
    find("[data-check-in-prompt-close]").click
    assert_no_selector "[data-check-in-prompt]", visible: :visible
    visit play_pairings_path(@tournament.slug)
    assert_no_selector "[data-check-in-prompt]", visible: :visible
    # The You card still has Check in.
    visit play_event_path(@tournament.slug)
    assert_selector "[data-you] form[data-check-in]"
  end

  test "on a phone My events shows the prompt under its banner and Check in comes back to the list" do
    use_phone_viewport
    sign_in_as @me.player.user
    visit my_events_path
    within("[data-check-in-prompt]") { assert_link @tournament.name }
    assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=,
                    page.evaluate_script("document.documentElement.clientWidth")
    within("[data-check-in-prompt]") { click_button I18n.t("play.events.check_in") }
    assert_current_path my_events_path
    assert_no_selector "[data-check-in-prompt]"
  end
end
