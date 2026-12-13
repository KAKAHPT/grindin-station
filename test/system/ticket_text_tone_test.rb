# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-07: on a computer the text of an event ticket was too dark a grey; it takes the phone's tones: the
# line under the name almost white, the organizer and the registered count white.
class TicketTextToneTest < ApplicationSystemTestCase
  test "on a computer a ticket's text has the same tones as on a phone" do
    TournamentBuilder.build(players: 2, organizer: event_organizers(:standard_organizer), state: :registration_open)
    visit events_path
    ticket = "[data-upcoming-event]"
    assert_selector "#{ticket} .lp-evr-m"
    colour = ->(part) { page.evaluate_script("getComputedStyle(document.querySelector('#{ticket} #{part}')).color") }
    assert_equal "rgb(227, 230, 234)", colour.call(".lp-evr-m")
    assert_equal "rgb(255, 255, 255)", colour.call(".lp-evr-org")
    assert_equal "rgb(255, 255, 255)", colour.call("[data-ticket-count] b")
  end
end
