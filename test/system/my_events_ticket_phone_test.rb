# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-05, on a phone: the decklist field on a /my-events ticket was still the old near-black, and a ticket
# should grow a little while it is pressed, but not while a finger is on its buttons.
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
    visit my_events_path
  end

  test "the ticket's decklist field is a lighter grey than the ticket" do
    field = "#{@ticket} [data-my-decklist-form] input[type=text]"
    assert_selector field
    assert_operator seen(field), :>=, seen(@ticket) + 40, "the decklist field is not clearly lighter than the ticket"
  end

  test "a ticket grows a little while a finger presses it, not on its buttons or while typing in its field" do
    press =
      lambda do |target|
        page.evaluate_script(<<~JS)
          (() => {
            const el = document.querySelector("#{@ticket}").querySelector("#{target}");
            el.dispatchEvent(new PointerEvent("pointerdown", { bubbles: true, pointerType: "touch" }));
            return document.querySelector("#{@ticket}").classList.contains("is-pressed");
          })()
        JS
      end

    assert_not press.call("input[type=text]"), "pressing the decklist field does not grow the ticket"
    # Owner, 2026-12-05: the ticket must not move while a finger is on one of its buttons.
    assert_not press.call(".lp-evr-act .btn"), "pressing View event does not grow the ticket"
    assert press.call(".lp-evr-cov"), "pressing the ticket grows it"
    sleep 0.4 # the 0.16 s growth
    scale = page.evaluate_script("new DOMMatrix(getComputedStyle(document.querySelector(\"#{@ticket}\")).transform).a")
    assert_in_delta 1.03, scale, 0.005
  end
end
