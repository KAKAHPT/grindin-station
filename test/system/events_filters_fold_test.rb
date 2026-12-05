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
  end

  test "on a wide screen there is no Filters button and the filters show as before" do
    visit events_path
    assert_no_selector "[data-filter-fold-toggle]", visible: :visible
    assert_selector "form[data-filter-bar] select", visible: :visible, minimum: 4
  end
end
