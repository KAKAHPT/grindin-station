# frozen_string_literal: true

require "application_system_test_case"

# Changing a list's view or filters keeps the page where it was (owner, 2026-12-05): Grid · List, the filters (a
# segment, a select, the search), a chip's ✕ and Upcoming · Past reload the page, and Turbo used to jump to the top.
class FiltersKeepScrollTest < ApplicationSystemTestCase
  setup do
    # A featured event above the bar, so the page can be scrolled down to it.
    events(:medium_tournament).update!(featured: true)
    use_phone_viewport(width: 390, height: 420)
    visit events_path
  end

  test "Grid · List keeps the page where it was" do
    find(".filter-fold-btn").click
    before = scroll_to("[data-desk-bar]")
    find("[data-phone-view] a", text: I18n.t("events.view.list")).click
    assert_current_path(/view=list/)
    assert_stays_near before
  end

  test "a select in the filters keeps the page where it was" do
    find(".filter-fold-btn").click
    before = scroll_to("[data-desk-bar]")
    select_box = first("form[data-filter-bar] select")
    value = select_box.all("option").map(&:value).find(&:present?)
    select_box.execute_script("this.value = arguments[0]; this.dispatchEvent(new Event('change', { bubbles: true }))",
                              value)
    assert_current_path(/\?/)
    assert_stays_near before
  end

  # /tournaments: on /events a phone has the switch in the Filters drawer.
  test "Upcoming · Past keeps the page where it was" do
    visit tournaments_path
    before = scroll_to("[data-list-filter]")
    find("[data-list-filter] a", text: I18n.t("lists.past")).click
    assert_current_path(/filter=past/)
    assert_stays_near before
  end

  private

  # Scrolls so the element sits just below the bar and returns the page's scroll position (64, not 120: on a phone
  # the banner is half as tall since 2026-12-06, so its switch starts higher up the page).
  def scroll_to(selector)
    page.execute_script("window.scrollTo(0, 0); window.scrollBy(0, document.querySelector(#{selector.to_json})" \
                        ".getBoundingClientRect().top - 64)")
    scrolled = page.evaluate_script("window.scrollY")
    assert_operator scrolled, :>, 40, "the page is scrolled down"
    scrolled
  end

  def assert_stays_near(before)
    page.document.synchronize(3) do
      now = page.evaluate_script("window.scrollY")
      raise Capybara::ExpectationNotMet, "scrolled to #{now}, was #{before}" unless (now - before).abs <= 30
    end
  end
end
