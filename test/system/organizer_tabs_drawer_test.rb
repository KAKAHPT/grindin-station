# frozen_string_literal: true

require "application_system_test_case"

# Organizer mode on a phone (owner, 2026-12-05): an event's tabs fold into one button with the open tab's name that
# opens them as a menu from the left, as on the public event pages and the leagues; wide screens keep the tabs.
class OrganizerTabsDrawerTest < ApplicationSystemTestCase
  setup do
    @tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
    sign_in_as users(:organizer_user)
  end

  test "on a phone a tournament's tabs open as a menu from the left and lead to the chosen tab" do
    use_phone_viewport
    visit organizer_tournament_path(@tournament)
    assert_no_selector "nav.tabs a", text: I18n.t("organizer.shell.tabs.roster")
    assert_selector "[data-tabs-drawer-open]", text: I18n.t("organizer.shell.tabs.overview")

    find("[data-tabs-drawer-open]").click
    within(".tabs-drawer") do
      assert_selector "a[aria-current=page]", text: I18n.t("organizer.shell.tabs.overview")
      click_link I18n.t("organizer.shell.tabs.roster")
    end
    assert_selector "[data-tabs-drawer-open]", text: I18n.t("organizer.shell.tabs.roster")
    assert_no_selector ".tabs-drawer[data-open=true]"
  end

  test "on a phone a league's desk tabs fold into the same menu" do
    league = LeagueBuilder.build(players: 5, organizer: users(:organizer_user).event_organizer)
    use_phone_viewport
    visit organizer_league_path(league)
    assert_selector "[data-tabs-drawer-open]"
    assert_no_selector "nav.tabs a", visible: :visible
  end

  # Owner, 2026-12-09 (staging, a league in Organizer mode): with the menu open and the page scrolled down to the
  # footer, the menu was cut off half way: it must cover the screen from top to bottom wherever the page is.
  test "on a phone the open menu covers the whole screen even at the bottom of the page" do
    league = LeagueBuilder.build(players: 5, organizer: users(:organizer_user).event_organizer)
    use_phone_viewport
    visit organizer_league_path(league)
    find("[data-tabs-drawer-open]").click
    assert_selector ".tabs-drawer[data-open=true]"
    page.execute_script("window.scrollTo(0, document.documentElement.scrollHeight)")
    sleep 0.3
    top, bottom = evaluate_script("(r => [Math.round(r.top), Math.round(r.bottom)])" \
                                  "(document.querySelector('.tabs-drawer').getBoundingClientRect())")
    assert_equal 0, top, "the menu starts at the top of the screen"
    assert_operator bottom, :>=, page.evaluate_script("window.innerHeight") - 1, "the menu reaches the bottom"
    assert evaluate_script("!!document.elementFromPoint(30, window.innerHeight - 30)?.closest('.tabs-drawer')"),
           "nothing is painted over the menu's bottom"
    # Safari on an iPhone cuts a fixed menu held in a sticky bar at the end of a clipping box (the page part above the
    # footer); Chrome does not. While the menu is open neither may be around it.
    assert_empty boxes_holding_drawer, "no sticky or clipping box around the open menu"
    # Owner, 2026-12-09: the page behind the menu showing through a little less (0.48 before).
    assert_equal "rgba(56, 62, 70, 0.58)",
                 evaluate_script("getComputedStyle(document.querySelector('.tabs-drawer')).backgroundColor")
  end

  test "on a wide screen the tournament's folder tabs stay and the menu button is hidden" do
    visit organizer_tournament_path(@tournament)
    assert_selector "nav.tabs a", text: I18n.t("organizer.shell.tabs.roster")
    assert_no_selector "[data-tabs-drawer-open]"
  end

  private

  def boxes_holding_drawer
    evaluate_script(<<~JS)
      (() => {
        const out = [];
        for (let a = document.querySelector(".tabs-drawer").parentElement; a && a !== document.body; a = a.parentElement) {
          const s = getComputedStyle(a);
          if (s.position === "sticky" || ["hidden", "clip"].includes(s.overflowY)) out.push(`${a.tagName}.${a.className}`);
        }
        return out;
      })()
    JS
  end
end
