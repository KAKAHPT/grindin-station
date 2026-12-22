# frozen_string_literal: true

require "application_system_test_case"

# Upcoming · Past on /events must not flash (owner, 2026-12-06, on a phone). It was a full Turbo visit: from the second
# tap Turbo first painted its stored copy of the page at the top, then swapped the whole body (banner art included)
# and only then scrolled back down. The switch now refreshes the page in place: same body, no frame at the top.
class EventsSwitchNoFlashTest < ApplicationSystemTestCase
  # Notes the body and, on every frame, the scroll position, so a swapped page or a jump shows up afterwards.
  WATCH = <<~JS
    window.__switchBody = document.body;
    window.__switchFrames = [];
    (function tick() { window.__switchFrames.push(window.scrollY); requestAnimationFrame(tick); })();
  JS

  setup do
    # A featured event above the bar, so the page can be scrolled down to it.
    events(:medium_tournament).update!(featured: true)
    use_phone_viewport(width: 390, height: 420)
    visit events_path
  end

  # /tournaments, where the switch is still in a banner on a phone: on /events it is in the Filters drawer.
  test "Upcoming · Past refreshes the page in place, without a frame at the top" do
    visit tournaments_path
    page.execute_script("window.scrollTo(0, 0); window.scrollBy(0, document.querySelector('[data-list-filter]')" \
                        ".getBoundingClientRect().top - 64)")
    before = page.evaluate_script("window.scrollY")
    assert_operator before, :>, 40, "the page is scrolled down"
    page.execute_script(WATCH)

    [["lists.past", /filter=past/], ["lists.upcoming", %r{/tournaments\z}], ["lists.past", /filter=past/]]
      .each do |label, path|
      find("[data-list-filter] a", text: I18n.t(label)).click
      assert_current_path(path)
      assert_selector "[data-list-filter] a[aria-current='page']", text: I18n.t(label)
    end

    assert_in_place before
  end

  # Owner, 2026-12-06, on an iPhone: Grid · List still jumped to the top for a frame and came back.
  test "Grid · List refreshes the page in place, without a frame at the top" do
    find("[data-filter-fold-toggle]").click
    page.execute_script("window.scrollTo(0, 0); window.scrollBy(0, document.querySelector('[data-desk-bar]')" \
                        ".getBoundingClientRect().top - 60)")
    before = page.evaluate_script("window.scrollY")
    assert_operator before, :>, 40, "the page is scrolled down"
    page.execute_script(WATCH)

    %w[list grid list].each do |view|
      find("[data-phone-view] a", text: I18n.t("events.view.#{view}")).click
      assert_current_path(/view=#{view}/)
      assert_selector "[data-phone-view] a[aria-pressed='true']", text: I18n.t("events.view.#{view}")
    end

    assert_in_place before
  end

  # Owner, 2026-12-06, on an iPhone with the filters closed: Upcoming → Past flashed the Filters button light and the
  # row twitched. Past adds a hidden "filter" field to the bar's form; it was the form's first child, so the morph
  # shifted every sibling by one: it took the Filters button, the shade and the panel out and turned the hidden
  # submit button (transparent, light text) into the Filters button, whose colours then faded in. With the filters
  # open the morph also dropped the open marks, which the controller put back a moment later.
  FOLD_WATCH = <<~JS
    (() => {
      const form = document.querySelector("form[data-filter-fold]");
      const marks = (node) => node.matches?.("[data-filter-fold-toggle], #filter-fold-panel, label, [data-filter-fold-shade]");
      window.__fold = { button: form.querySelector("[data-filter-fold-toggle]"), moved: 0, flips: [] };
      new MutationObserver((list) => list.forEach((change) => {
        if (change.type === "childList") window.__fold.moved += [...change.removedNodes].filter(marks).length;
        else if (marks(change.target) && change.oldValue !== change.target.getAttribute(change.attributeName)) window.__fold.flips.push(change.attributeName);
      })).observe(form, { subtree: true, childList: true, attributes: true, attributeOldValue: true,
                          attributeFilter: ["data-open", "aria-expanded", "class", "type"] });
    })()
  JS

  test "Upcoming · Past leaves the closed Filters button and its row alone" do
    assert_fold_untouched(open: false)
  end

  test "Upcoming · Past keeps the open filters open, without closing and reopening them" do
    find("[data-filter-fold-toggle]").click
    assert_selector "#filter-fold-panel[data-open]"
    assert_fold_untouched(open: true)
  end

  private

  def assert_fold_untouched(open:)
    page.execute_script(FOLD_WATCH)
    switch_list("lists.past", /filter=past/)
    switch_list("lists.upcoming", %r{/events\z})
    switch_list("lists.past", /filter=past/)

    assert page.evaluate_script("document.querySelector('[data-filter-fold-toggle]') === window.__fold.button"),
           "the Filters button is another element"
    assert_equal 0, page.evaluate_script("window.__fold.moved"), "the search, the button or the panel left the page"
    assert_equal [], page.evaluate_script("window.__fold.flips"), "an attribute of the fold flipped"
    assert_selector "[data-filter-fold-toggle][aria-expanded='#{open}']"
    assert_selector "#filter-fold-panel#{open ? '[data-open]' : ':not([data-open])'}", visible: :all
  end

  def switch_list(label, path)
    # In the drawer, open or not.
    find("[data-phone-when] a", text: I18n.t(label), visible: :all).execute_script("this.click()")
    assert_current_path(path)
    assert_selector "[data-phone-when] a[aria-current='page']", text: I18n.t(label), visible: :all
  end

  def assert_in_place(before)
    assert page.evaluate_script("document.body === window.__switchBody"), "the page was swapped, not refreshed in place"
    lowest = page.evaluate_script("Math.min(...window.__switchFrames)")
    assert_operator lowest, :>=, before - 30, "a frame was drawn at #{lowest}, the page was at #{before}"
  end
end
