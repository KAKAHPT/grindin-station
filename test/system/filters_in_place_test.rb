# frozen_string_literal: true

require "application_system_test_case"

# The filters refresh the list in place (application.js), like the search.
class FiltersInPlaceTest < ApplicationSystemTestCase
  setup do
    TournamentBuilder.build(players: 2, organizer: event_organizers(:standard_organizer), state: :registration_open)
  end

  # Owner, 2026-12-07: choosing a filter in the open drawer flashed on a computer. The select, the season buttons and
  # a chip's ✕ loaded a whole new page, so the drawer was drawn closed and opened again. Now the page is refreshed in
  # place, like the search: the drawer is the very same element, never closed in between.
  test "on a computer a filter refreshes the list in place, the drawer never closes" do
    visit events_path
    find("[data-filter-fold-toggle]").click
    assert_selector ".filter-fold-panel[data-open]"
    watch_drawer

    find("form[data-filter-bar] select[name=sort] option:last-child").select_option
    assert_current_path(/sort=/)
    assert_drawer_untouched "a select"

    find("form[data-filter-bar] .filter-fold-panel .seg a:not(.seg-on)", text: /\A\d{4}\z/, match: :first).click
    assert_current_path(/season=\d{4}/)
    assert_drawer_untouched "a season button"

    assert_selector "[data-filter-chips] [data-chip] a", visible: :all
    page.execute_script("document.querySelector('[data-filter-chips] [data-chip] a').click()")
    assert_no_current_path(/season=\d{4}/)
    assert_drawer_untouched "a chip's ✕"
  end

  private

  # Marks the drawer and counts every time it loses its open mark or is taken out of the page.
  def watch_drawer
    page.execute_script(<<~JS)
      window.__drawer = document.querySelector(".filter-fold-panel");
      window.__drawerClosed = 0;
      new MutationObserver(() => {
        if (!document.querySelector(".filter-fold-panel")?.hasAttribute("data-open")) window.__drawerClosed += 1;
      }).observe(document.documentElement, { attributes: true, childList: true, subtree: true });
    JS
  end

  def assert_drawer_untouched(by)
    assert_selector ".filter-fold-panel[data-open]"
    state = page.evaluate_script("({ same: window.__drawer === document.querySelector('.filter-fold-panel'), " \
                                 "closed: window.__drawerClosed })")
    assert_equal({ "same" => true, "closed" => 0 }, state, "#{by} redrew or closed the drawer")
  end
end
