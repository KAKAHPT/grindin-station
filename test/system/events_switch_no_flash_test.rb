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
    use_phone_viewport(width: 390, height: 420)
    visit events_path
  end

  test "Upcoming · Past refreshes the page in place, without a frame at the top" do
    page.execute_script("window.scrollTo(0, 0); window.scrollBy(0, document.querySelector('[data-list-filter]')" \
                        ".getBoundingClientRect().top - 120)")
    before = page.evaluate_script("window.scrollY")
    assert_operator before, :>, 40, "the page is scrolled down"
    page.execute_script(WATCH)

    [["lists.past", /filter=past/], ["lists.upcoming", %r{/events\z}], ["lists.past", /filter=past/]]
      .each do |label, path|
      find("[data-list-filter] a", text: I18n.t(label)).click
      assert_current_path(path)
      assert_selector "[data-list-filter] a[aria-current='page']", text: I18n.t(label)
    end

    assert_in_place before
  end

  # Owner, 2026-12-06, on an iPhone: Grid · List still jumped to the top for a frame and came back.
  test "Grid · List refreshes the page in place, without a frame at the top" do
    page.execute_script("window.scrollTo(0, 0); window.scrollBy(0, document.querySelector('[data-view-switch]')" \
                        ".getBoundingClientRect().top - 120)")
    before = page.evaluate_script("window.scrollY")
    assert_operator before, :>, 40, "the page is scrolled down"
    page.execute_script(WATCH)

    %w[list grid list].each do |view|
      find("[data-view-switch] a", text: I18n.t("events.view.#{view}")).click
      assert_current_path(/view=#{view}/)
      assert_selector "[data-view-switch] a[aria-pressed='true']", text: I18n.t("events.view.#{view}")
    end

    assert_in_place before
  end

  private

  def assert_in_place(before)
    assert page.evaluate_script("document.body === window.__switchBody"), "the page was swapped, not refreshed in place"
    lowest = page.evaluate_script("Math.min(...window.__switchFrames)")
    assert_operator lowest, :>=, before - 30, "a frame was drawn at #{lowest}, the page was at #{before}"
  end
end
