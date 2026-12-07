# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-07: on a computer the search on /organizers filled the whole row. It is a short box on the left now,
# with the country filter right beside it.
class OrganizersSearchTest < ApplicationSystemTestCase
  test "on a computer the organizers search is a short box with the country filter beside it" do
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
  end
end
