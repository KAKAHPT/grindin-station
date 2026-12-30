# frozen_string_literal: true

require "application_system_test_case"

# /organizers has the bar of /events: a short search with the Filters button beside it, everything else in the drawer.
class OrganizersSearchTest < ApplicationSystemTestCase
  # The width of the search, the space between it and the button, and whether they share a line inside the screen.
  def bar
    page.evaluate_script(<<~JS)
      (() => {
        const bar = document.querySelector("[data-organizer-filters] form");
        const search = bar.querySelector("input[type=search]").closest("label").getBoundingClientRect();
        const button = bar.querySelector("[data-filter-fold-toggle]").getBoundingClientRect();
        return { width: search.width, gap: button.left - search.right, inside: button.right <= window.innerWidth,
                 same_line: Math.abs((search.top + search.bottom) - (button.top + button.bottom)) < 8 };
      })()
    JS
  end

  test "on a tablet the search is a short box with the Filters button beside it, and how many there are" do
    page.current_window.resize_to(1024, 900)
    visit organizers_path

    assert_selector "[data-organizers-count]"
    assert_operator bar["width"], :<=, 420
    assert_operator bar["gap"], :<=, 12
    assert bar["same_line"]
  ensure
    page.current_window.resize_to(1280, 960)
  end

  test "on a phone the search and the Filters button share one line, and the drawer has the country and the order" do
    use_phone_viewport(width: 375, height: 812)
    visit organizers_path

    assert bar["same_line"], "the search and Filters are on two lines"
    assert bar["inside"], "Filters runs off the screen"
    find("[data-filter-fold-toggle]").click
    assert_selector "#filter-fold-panel[data-open] select[name=country]"
    find("#filter-fold-panel select[name=sort]")
    find("[data-filter-fold-done]").click
    assert_no_selector "#filter-fold-panel[data-open]"
  end
end
