# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-07: on a computer the grey text of an event ticket (the line under the name, the organizer, the state,
# "registered") was too dark; it is one tone lighter. A sold-out event keeps its red. Phones already have it near white.
class TicketTextToneTest < ApplicationSystemTestCase
  test "on a computer the grey text of a ticket is one tone lighter" do
    TournamentBuilder.build(players: 2, organizer: event_organizers(:standard_organizer), state: :registration_open)
    visit events_path
    ticket = "[data-upcoming-event]"
    assert_selector "#{ticket} .lp-evr-m"
    %w[.lp-evr-m .lp-evr-org .lp-evr-n].each do |part|
      colour = page.evaluate_script("getComputedStyle(document.querySelector('#{ticket} #{part}')).color")
      assert_equal "rgb(205, 211, 218)", colour, "#{part} is not the lighter grey"
    end
  end
end
