# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-05, on a phone: the decklist field on a /my-events ticket was still the old near-black. A pressed
# ticket stays still (2026-12-07).
class MyEventsTicketPhoneTest < ApplicationSystemTestCase
  include SeenColour

  setup do
    @tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                          state: :registration_open)
    @user = users(:player_one)
    @tournament.event_participants.first.update!(player: @user.player)
    @ticket = "[data-upcoming-event='#{@tournament.slug}']"
    use_phone_viewport
    sign_in_as(@user)
    visit my_events_path(view: "grid")
  end

  test "the ticket's decklist field is a lighter grey than the ticket" do
    field = "#{@ticket} [data-my-decklist-form] input[type=text]"
    assert_selector field
    assert_operator seen(field), :>=, seen(@ticket) + 40, "the decklist field is not clearly lighter than the ticket"
  end

  # Owner, 2026-12-07: with the groups sliding sideways on a phone, a pressed ticket stays still: no growth, no
  # banner zoom (the growth of 2026-12-05 is gone).
  test "a ticket does not grow or move while a finger presses it" do
    page.execute_script(<<~JS)
      document.querySelector("#{@ticket} .lp-evr-cov")
        .dispatchEvent(new PointerEvent("pointerdown", { bubbles: true, pointerType: "touch" }));
    JS
    sleep 0.3
    transform = page.evaluate_script("getComputedStyle(document.querySelector(\"#{@ticket}\")).transform")
    assert_includes ["none", "matrix(1, 0, 0, 1, 0, 0)"], transform
    assert_no_selector "#{@ticket}.is-pressed"
  end
end
