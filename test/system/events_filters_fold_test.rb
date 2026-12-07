# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-05: on a phone the events filters took five rows. Now one row (search, a Filters button, Grid · List);
# the filters open under it with the button and stay open while the visitor filters. Wide screens are unchanged.
class EventsFiltersFoldTest < ApplicationSystemTestCase
  setup do
    TournamentBuilder.build(players: 2, organizer: event_organizers(:standard_organizer), state: :registration_open)
  end

  test "on a phone the filters fold behind a Filters button on one row with the search and Grid · List" do
    use_phone_viewport(width: 375, height: 812)
    visit events_path

    button = find("[data-filter-fold-toggle]", text: I18n.t("filters.toggle"))
    assert_no_selector "form[data-filter-bar] select", visible: :visible
    tops = page.evaluate_script(<<~JS)
      ["form[data-filter-bar] > label", "[data-filter-fold-toggle]", "[data-view-switch]"].map((selector) => {
        const box = document.querySelector(selector).getBoundingClientRect();
        return Math.round(box.top + box.height / 2);
      })
    JS
    assert_operator tops.max - tops.min, :<=, 4, "search, Filters and Grid · List share one row"
    assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth")

    button.click
    assert_equal "true", button["aria-expanded"]
    assert_selector "form[data-filter-bar] select", visible: :visible, minimum: 4
    assert_selector "form[data-filter-bar] .seg", visible: :visible

    # Choosing a filter reloads the page; the filters stay open.
    find("form[data-filter-bar] select[name=sort] option:last-child").select_option
    assert_current_path(/sort=/)
    assert_selector "form[data-filter-bar] select", visible: :visible, minimum: 4

    # Typing in the search refreshes the list in place (search as you type); the filters stay open.
    find("form[data-filter-bar] input[type=search]").send_keys("Zz")
    assert_current_path(/q=Zz/)
    assert_selector "form[data-filter-bar] select", visible: :visible, minimum: 4
  end

  # Owner, 2026-12-06: on a computer too the filters hide behind the Filters button; they come in from the right edge
  # of the screen in a glass drawer, one under the other, over a darkened page (option C of three).
  test "on a computer the filters open in a drawer from the right and close with the cross, the shade or Escape" do
    visit events_path

    button = find("[data-filter-fold-toggle]", text: I18n.t("filters.toggle"))
    assert_no_selector "form[data-filter-bar] select", visible: :visible
    tops = page.evaluate_script(<<~JS)
      ["form[data-filter-bar] > label", "[data-filter-fold-toggle]", "[data-view-switch]"].map((selector) => {
        const box = document.querySelector(selector).getBoundingClientRect();
        return Math.round(box.top + box.height / 2);
      })
    JS
    assert_operator tops.max - tops.min, :<=, 4, "search, Filters and Grid · List share one row"

    button.click
    assert_equal "true", button["aria-expanded"]
    assert_drawer_open
    assert_selector "[data-filter-fold-shade]", visible: :visible

    find("[data-filter-fold-close]").click
    assert_no_selector "form[data-filter-bar] select", visible: :visible
    assert_equal "false", button["aria-expanded"]

    button.click
    assert_drawer_open
    find("body").send_keys(:escape)
    assert_no_selector "form[data-filter-bar] select", visible: :visible

    button.click
    assert_drawer_open
    page.execute_script("document.querySelector('[data-filter-fold-shade]').click()")
    assert_no_selector "form[data-filter-bar] select", visible: :visible
  end

  test "on a computer the drawer stays open while the visitor filters" do
    visit events_path
    find("[data-filter-fold-toggle]").click
    assert_drawer_open

    find("form[data-filter-bar] select[name=sort] option:last-child").select_option
    assert_current_path(/sort=/)
    assert_drawer_open
  end

  # Owner, 2026-12-07: choosing a filter in the open drawer flashed on a computer. The select, the season buttons and
  # a chip's ✕ loaded a whole new page, so the drawer was drawn closed and opened again. Now the page is refreshed in
  # place, like the search: the drawer is the very same element, never closed in between.
  test "on a computer a filter refreshes the list in place, the drawer never closes" do
    visit events_path
    find("[data-filter-fold-toggle]").click
    assert_drawer_open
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

  def assert_drawer_open
    assert_selector "form[data-filter-bar] select", visible: :visible, minimum: 4
    box = settled_drawer_box
    assert_equal "fixed", box["position"]
    assert_in_delta box["screen"], box["right"], 1, "the drawer reaches the right edge"
    assert_equal 0, box["top"]
    assert_in_delta box["height"], box["bottom"], 1, "the drawer is as tall as the screen"
    assert_operator box["width"], :<, box["screen"] / 2
  end

  # The drawer slides in for 0.3 s; read it once it has stopped.
  def settled_drawer_box
    deadline = Time.current + 2
    loop do
      box = drawer_box
      return box if (box["right"] - box["screen"]).abs <= 1 || Time.current > deadline

      sleep 0.05
    end
  end

  def drawer_box
    page.evaluate_script(<<~JS)
      (() => {
        const panel = document.querySelector(".filter-fold-panel");
        const rect = panel.getBoundingClientRect();
        return { position: getComputedStyle(panel).position, right: Math.round(rect.right), top: Math.round(rect.top),
                 bottom: Math.round(rect.bottom), width: Math.round(rect.width),
                 // The page's own width and height: a visible scrollbar (Linux CI) is not part of it.
                 screen: document.documentElement.clientWidth, height: document.documentElement.clientHeight };
      })()
    JS
  end
end
