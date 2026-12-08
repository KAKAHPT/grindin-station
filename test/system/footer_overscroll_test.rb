# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-05: on a phone, pulling past the end of a page (the rubber-band bounce) showed the page's mosaic
# under the site footer, so the footer looked unstuck from the bottom. The page canvas behind everything is the
# footer's own dark (#1b1e22), so whatever shows past the end continues the footer. Pulled down from the top, the
# same dark shows above the top bar, which is that dark too, so the header does not look unstuck either. Every page,
# Organizer mode included (the full site footer there too since 2026-12-05). The card mosaic behind the page is fixed
# to the screen, so the bounce still showed it under the footer on an iPhone: the page itself does not bounce past its
# ends any more (overscroll-behavior-y: none on html and body).
class FooterOverscrollTest < ApplicationSystemTestCase
  FOOTER = "getComputedStyle(document.querySelector('[data-site-footer]')).backgroundColor"
  CANVAS = "getComputedStyle(document.documentElement).backgroundColor"
  # The bar's dark is on its ::before (its glass, so the menus inside it can blur the page; 2026-12-08).
  BAR = "getComputedStyle(document.querySelector('header.topbar'), '::before').backgroundColor"
  BAR_DARK = "rgba(27, 30, 34, 0.9)"

  test "past the footer and above the top bar the page continues in the bars' dark on every layout" do
    tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
    use_phone_viewport

    [events_path, play_event_path(tournament.slug), privacy_path].each do |path|
      visit path
      assert_selector "[data-site-footer]"
      assert_equal page.evaluate_script(FOOTER), page.evaluate_script(CANVAS), "the canvas on #{path}"
      assert_equal BAR_DARK, page.evaluate_script(BAR), "the top bar matches the canvas on #{path}"
      assert_no_bounce path
    end
  end

  test "Organizer mode ends with the site footer, and the canvas matches it" do
    sign_in_as users(:organizer_user)
    use_phone_viewport
    visit organizer_root_path
    assert_selector "[data-site-footer]"
    assert_equal page.evaluate_script(FOOTER), page.evaluate_script(CANVAS)
    assert_equal BAR_DARK, page.evaluate_script(BAR), "the top bar matches the canvas"
    assert_no_bounce organizer_root_path
  end

  private

  def assert_no_bounce(path)
    %w[documentElement body].each do |element|
      assert_equal "none", page.evaluate_script("getComputedStyle(document.#{element}).overscrollBehaviorY"),
                   "the page bounces past its ends on #{path} (#{element})"
    end
  end
end
