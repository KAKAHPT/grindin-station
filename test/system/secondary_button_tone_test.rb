# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-05: the dark buttons (View event, Drop, Past events, Leave the league, the standings' buttons: every
# button_classes(:secondary)) were near-black; they are a mid grey now (option 2 of 3), on every page.
class SecondaryButtonToneTest < ApplicationSystemTestCase
  test "the secondary buttons on My events are a mid grey, not near black" do
    user = users(:player_one)
    tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                         state: :registration_open)
    tournament.event_participants.first.update!(player: user.player)
    use_phone_viewport
    sign_in_as(user)
    visit my_events_path

    button = "[data-upcoming-event='#{tournament.slug}'] .btn-secondary"
    assert_selector button
    image = page.evaluate_script("getComputedStyle(document.querySelector(#{button.to_json})).backgroundImage")
    assert_equal "linear-gradient(rgb(95, 102, 112) 0%, rgb(82, 89, 98) 100%)", image
  end

  # Register (button_classes(:light)) a step lighter than View event beside it (owner, 2026-12-05).
  test "Register on a ticket is a little lighter than View event" do
    tournament = TournamentBuilder.build(players: 2, organizer: event_organizers(:standard_organizer),
                                         state: :registration_open)
    use_phone_viewport
    visit events_path

    ticket = "[data-upcoming-event='#{tournament.slug}']"
    assert_selector "#{ticket} [data-register]"
    register = "#{ticket} [data-register]".to_json
    image = page.evaluate_script("getComputedStyle(document.querySelector(#{register})).backgroundImage")
    assert_equal "linear-gradient(rgb(108, 116, 126) 0%, rgb(94, 101, 110) 100%)", image
  end
end
