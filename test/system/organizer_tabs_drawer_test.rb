# frozen_string_literal: true

require "application_system_test_case"

# Organizer mode on a phone (owner, 2026-12-05): an event's tabs fold into one button with the open tab's name that
# opens them as a short menu under it, as on the public event pages and the leagues; wide screens keep the tabs.
class OrganizerTabsDrawerTest < ApplicationSystemTestCase
  setup do
    @tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
    sign_in_as users(:organizer_user)
  end

  test "on a phone a tournament's tabs open as a menu from the left and lead to the chosen tab" do
    use_phone_viewport
    visit organizer_tournament_path(@tournament)
    assert_no_selector "nav.tabs a", text: I18n.t("organizer.shell.tabs.roster")
    assert_selector "[data-tabs-drawer-here]", text: I18n.t("organizer.shell.tabs.overview")

    find("[data-tabs-drawer-open]").click
    within(".tabs-drawer") do
      assert_selector "a[aria-current=page]", text: I18n.t("organizer.shell.tabs.overview")
      click_link I18n.t("organizer.shell.tabs.roster")
    end
    assert_selector "[data-tabs-drawer-here]", text: I18n.t("organizer.shell.tabs.roster")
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
  # footer, the menu was cut off half way. Since 2026-12-15 (option E1) the menu hangs from the held bar and the page
  # behind it does not scroll while it is open, so it stays whole on the screen under the bar, unclipped.
  test "on a phone the open menu stays whole under its bar and the page behind does not scroll" do
    league = LeagueBuilder.build(players: 5, organizer: users(:organizer_user).event_organizer)
    use_phone_viewport
    visit organizer_league_path(league)
    find("[data-tabs-drawer-open]").click
    assert_selector ".tabs-drawer[data-open=true]"
    before = evaluate_script("window.scrollY")
    page.driver.browser.action.scroll_by(0, 3000).perform
    sleep 0.3
    assert_equal before, evaluate_script("window.scrollY"), "the page behind the open menu stays where it was"
    box = evaluate_script(<<~JS)
      (() => { const bar = document.querySelector("[data-tabs-drawer-open]").getBoundingClientRect();
               const r = document.querySelector(".tabs-drawer").getBoundingClientRect();
               return { gap: Math.round(r.top - bar.bottom), top: Math.round(r.top), bottom: Math.round(r.bottom),
                        seen: !!document.elementFromPoint(r.left + 40, r.bottom - 20)?.closest(".tabs-drawer") }; })()
    JS
    assert_operator box["top"], :>=, 0, "the menu starts on the screen"
    assert_operator box["bottom"], :<=, page.evaluate_script("window.innerHeight"), "and ends on it"
    assert_operator box["gap"], :<=, 16, "right under its button"
    assert box["seen"], "nothing is painted over the menu's bottom"
    assert_empty boxes_clipping_drawer, "no clipping box around the open menu"
    assert_equal "rgba(24, 27, 31, 0.92)",
                 evaluate_script("getComputedStyle(document.querySelector('.tabs-drawer')).backgroundColor")
  end

  test "on a wide screen the tournament's folder tabs stay and the menu button is hidden" do
    visit organizer_tournament_path(@tournament)
    assert_selector "nav.tabs a", text: I18n.t("organizer.shell.tabs.roster")
    assert_no_selector "[data-tabs-drawer-open]"
  end

  private

  def boxes_clipping_drawer
    evaluate_script(<<~JS)
      (() => {
        const out = [];
        for (let a = document.querySelector(".tabs-drawer").parentElement; a && a !== document.body; a = a.parentElement) {
          const s = getComputedStyle(a);
          if (["hidden", "clip"].includes(s.overflowY)) out.push(`${a.tagName}.${a.className}`);
        }
        return out;
      })()
    JS
  end
end
