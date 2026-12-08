# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-05: the dark buttons (View event, Drop, Past events, Leave the league, the standings' buttons: every
# button_classes(:secondary)) were near-black; they are a mid grey now (option 2 of 3), on every page.
# Owner, 2026-12-07: on the event tickets they are one tone lighter still, Register is white, the text 12 px.
# Owner, later that day: that lighter grey clashed; on the tickets View event (Drop, Leave) is a dark grey now, white
# text, on phones and computers (option B of 3).
class SecondaryButtonToneTest < ApplicationSystemTestCase
  test "the secondary buttons on a My events ticket are a dark grey with white text, 12 px" do
    user = users(:player_one)
    tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                         state: :registration_open)
    tournament.event_participants.first.update!(player: user.player)
    use_phone_viewport
    sign_in_as(user)
    visit my_events_path(view: "grid")

    button = "[data-upcoming-event='#{tournament.slug}'] .btn-secondary"
    assert_selector button
    assert_equal "rgb(42, 46, 52)", style_of(button, "backgroundColor")
    assert_equal "rgb(255, 255, 255)", style_of(button, "color")
    assert_steady_on_hover button
    assert_equal "12px", page.evaluate_script("getComputedStyle(document.querySelector(#{button.to_json})).fontSize")
  end

  test "View event on a ticket is the same dark grey on a computer" do
    tournament = TournamentBuilder.build(players: 2, organizer: event_organizers(:standard_organizer),
                                         state: :registration_open)
    visit events_path
    button = "[data-upcoming-event='#{tournament.slug}'] .btn-secondary"
    assert_selector button
    assert_equal "rgb(42, 46, 52)", style_of(button, "backgroundColor")
  end

  # Register (button_classes(:light)) is white on a ticket, so it stands out from View event beside it.
  test "Register on a ticket is white" do
    tournament = TournamentBuilder.build(players: 2, organizer: event_organizers(:standard_organizer),
                                         state: :registration_open)
    use_phone_viewport
    visit events_path

    ticket = "[data-upcoming-event='#{tournament.slug}']"
    assert_selector "#{ticket} [data-register]"
    assert_equal "rgb(240, 242, 245)", style_of("#{ticket} [data-register]", "backgroundColor")
    assert_steady_on_hover "#{ticket} [data-register]"
    cover = "#{ticket} .lp-evr-cov".to_json
    assert_equal "hidden", page.evaluate_script("getComputedStyle(document.querySelector(#{cover})).overflow"),
                 "the cover is clipped, so the banner's hover zoom cannot show under the shade"
  end

  private

  def style_of(selector, property)
    page.evaluate_script("getComputedStyle(document.querySelector(#{selector.to_json})).#{property}")
  end

  # The button blinked under the mouse (owner, 2026-12-07): the hover swapped its gradient at once while the colour
  # under it eased in from nothing. Now the sheen on top never changes and only the solid colour under it eases.
  def assert_steady_on_hover(selector)
    sheen = style_of(selector, "backgroundImage")
    first(selector).hover
    assert_equal sheen, style_of(selector, "backgroundImage"), "the hover swaps the button's gradient, so it blinks"
    assert_not_equal "rgba(0, 0, 0, 0)", style_of(selector, "backgroundColor")
  end
end
