# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-06: on a very wide browser the site footer stayed in a 1040 px column in the middle while the top
# bar runs from edge to edge, so the footer did not follow the window. Its content now spans the same width as the
# top bar's (24 px from each edge), on the landing, the lists and the event pages.
class FooterFullWidthTest < ApplicationSystemTestCase
  EDGES = <<~JS
    (() => {
      const box = (sel) => document.querySelector(sel).getBoundingClientRect();
      const brand = box("header.topbar .topbar-brand"), foot = box("[data-site-footer] .sf-in"), grid = box("[data-site-footer] .sf-grid");
      return { brand: brand.left, left: grid.left, right: innerWidth - grid.right, foot: foot.width, width: innerWidth };
    })()
  JS

  test "on a wide browser the footer runs from edge to edge like the top bar" do
    tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride",
                                    width: 2200, height: 1100, deviceScaleFactor: 1, mobile: false)
    (@phone_sessions ||= []) << Capybara.session_name

    [root_path, events_path, play_event_path(tournament.slug)].each do |path|
      visit path
      assert_selector "[data-site-footer]"
      edges = page.evaluate_script(EDGES)
      assert_equal 2200, edges["width"]
      assert_in_delta edges["brand"], edges["left"], 1, "the footer starts where the top bar does on #{path}"
      assert_in_delta 24, edges["right"], 1, "the footer ends 24 px from the right edge on #{path}"
      assert_in_delta 2200, edges["foot"], 1, "the footer box spans the window on #{path}"
    end
  end
end
