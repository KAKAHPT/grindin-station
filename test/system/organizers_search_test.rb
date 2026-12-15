# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-07: on a computer the search on /organizers filled the whole row. It is a short box on the left now,
# with the country filter right beside it. From 1280 px the country is in the Filters drawer (owner, 2026-12-15,
# list_pages_computer_bar_test), so this is a tablet's row.
class OrganizersSearchTest < ApplicationSystemTestCase
  test "on a tablet the organizers search is a short box with the country filter beside it" do
    page.current_window.resize_to(1024, 900)
    visit organizers_path
    assert_selector "[data-organizer-filters] select[name=country]"
    box = page.evaluate_script(<<~JS)
      (() => {
        const bar = document.querySelector("[data-organizer-filters] form");
        const search = bar.querySelector("input[type=search]").closest("label").getBoundingClientRect();
        const select = bar.querySelector("select[name=country]").getBoundingClientRect();
        return { width: search.width, gap: select.left - search.right };
      })()
    JS
    assert_operator box["width"], :<=, 360
    assert_operator box["gap"], :<=, 12
  ensure
    page.current_window.resize_to(1280, 960)
  end

  # Owner, 2026-12-07: on a phone the search and the country filter sat on two lines; they share one now.
  test "on a phone the organizers search and the country filter sit side by side" do
    use_phone_viewport(width: 375, height: 812)
    visit organizers_path
    assert_selector "[data-organizer-filters] select[name=country]"
    row = page.evaluate_script(<<~JS)
      (() => {
        const bar = document.querySelector("[data-organizer-filters] form");
        const search = bar.querySelector("input[type=search]").closest("label").getBoundingClientRect();
        const select = bar.querySelector("select[name=country]").getBoundingClientRect();
        return { same_line: Math.abs(search.top - select.top) < 4, inside: select.right <= window.innerWidth };
      })()
    JS
    assert row["same_line"], "the search and the country filter are on two lines"
    assert row["inside"], "the country filter runs off the screen"
  end
end
