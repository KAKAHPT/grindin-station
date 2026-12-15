# frozen_string_literal: true

require "application_system_test_case"

# Owner on a phone, 2026-12-15 (Admin → Modules): with the site's menu open from the top bar's three lines, the
# page's own Menu button (the gold four squares, option E1) showed on top of it. That button is lifted only while
# its own list is open; the site's menu covers it like the rest of the page.
class SiteDrawerOverTabsTest < ApplicationSystemTestCase
  COVERED = <<~JS
    (() => {
      const r = document.querySelector("[data-tabs-drawer-open]").getBoundingClientRect();
      const hit = document.elementFromPoint(r.left + 30, r.top + r.height / 2);
      return !!hit && !!hit.closest(".topbar-panel");
    })()
  JS

  def open_site_menu
    find(".topbar-burger").click
    assert_selector ".topbar-panel[data-open=true]"
    sleep 0.3 # the drawer's slide
  end

  test "on a phone the site menu covers the page's Menu button (admin, Organizer mode, event)" do
    use_phone_viewport(width: 390, height: 844)
    sign_in_as users(:admin_user)
    visit admin_modules_path
    open_site_menu
    assert page.evaluate_script(COVERED), "the Menu button shows over the site menu on Admin"

    tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
    sign_in_as users(:organizer_user)
    visit organizer_tournament_path(tournament)
    open_site_menu
    assert page.evaluate_script(COVERED), "the Menu button shows over the site menu in Organizer mode"

    visit play_standings_path(tournament.slug)
    open_site_menu
    assert page.evaluate_script(COVERED), "the Menu button shows over the site menu on an event page"
  end

  test "on a phone the open Menu list still has its button over the shade" do
    use_phone_viewport(width: 390, height: 844)
    sign_in_as users(:admin_user)
    visit admin_modules_path
    find("[data-tabs-drawer-open]").click
    assert_selector ".tabs-drawer[data-open=true]"
    find("[data-tabs-drawer-open]").click
    assert_no_selector ".tabs-drawer[data-open=true]"
  end
end
