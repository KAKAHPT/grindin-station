# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-07: a very thin grey line runs round the top of an event ticket, the part with the banner (top and
# sides, not under it), to lift it a little; phones and computers alike.
class TicketCoverLineTest < ApplicationSystemTestCase
  test "the banner part of a ticket has a thin grey line on top and at the sides, none below" do
    TournamentBuilder.build(players: 2, organizer: event_organizers(:standard_organizer), state: :registration_open)
    [nil, [375, 812]].each do |size|
      use_phone_viewport(width: size[0], height: size[1]) if size
      visit events_path
      assert_selector "[data-upcoming-event] .lp-evr-cov"
      line = page.evaluate_script(<<~JS)
        (() => {
          const s = getComputedStyle(document.querySelector("[data-upcoming-event] .lp-evr-cov"), "::after");
          return { top: s.borderTopWidth, left: s.borderLeftWidth, bottom: s.borderBottomWidth, colour: s.borderTopColor };
        })()
      JS
      assert_equal "1px", line["top"], "no line on top at #{size.inspect}"
      assert_equal "1px", line["left"]
      assert_equal "0px", line["bottom"], "a line under the banner"
      assert_equal "rgba(255, 255, 255, 0.18)", line["colour"]
    end
  end
end
