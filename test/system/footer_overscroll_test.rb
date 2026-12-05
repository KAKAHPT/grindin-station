# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-05: on a phone, pulling past the end of a page (the rubber-band bounce) showed the page's mosaic
# under the site footer, so the footer looked unstuck from the bottom. The page canvas behind everything is the
# footer's own dark (#1b1e22), so whatever shows past the end continues the footer. Pulled down from the top, the
# same dark shows above the top bar, which is that dark too, so the header does not look unstuck either. Every page,
# Organizer mode included, whose short footer is a band in the same dark.
class FooterOverscrollTest < ApplicationSystemTestCase
  include SeenColour

  FOOTER = "getComputedStyle(document.querySelector('[data-site-footer]')).backgroundColor"
  CANVAS = "getComputedStyle(document.documentElement).backgroundColor"

  test "past the footer and above the top bar the page continues in the bars' dark on every layout" do
    tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
    use_phone_viewport

    [events_path, play_event_path(tournament.slug), privacy_path].each do |path|
      visit path
      assert_selector "[data-site-footer]"
      assert_equal page.evaluate_script(FOOTER), page.evaluate_script(CANVAS), "the canvas on #{path}"
      assert_in_delta seen("header.topbar"), 27 + 30 + 34, 12, "the top bar matches the canvas on #{path}"
    end
  end

  test "Organizer mode's short footer is the same dark band, and the canvas matches it" do
    sign_in_as users(:organizer_user)
    use_phone_viewport
    visit organizer_root_path
    footer = "getComputedStyle(document.querySelector('[data-organizer-footer]')).backgroundColor"
    assert_equal "rgb(27, 30, 34)", page.evaluate_script(footer)
    assert_equal "rgb(27, 30, 34)", page.evaluate_script(CANVAS)
    assert_in_delta seen("header.topbar"), 27 + 30 + 34, 12, "the top bar matches the canvas"
  end
end
