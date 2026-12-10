# frozen_string_literal: true

require "application_system_test_case"
require_relative "../support/rankings_fixture"

# The summary strip over the rankings table (players, events, organizers, last update) is a slim line: small figures
# beside their labels, the date on one line (owner, 2026-12-10; then a quarter larger, still well under the old 73 px).
class RankingsStripTest < ApplicationSystemTestCase
  include RankingsFixture

  test "the summary strip is a slim line" do
    build_rankings_world
    visit rankings_path
    assert_selector "[data-summary] [data-summary-updated]"

    look = page.evaluate_script(<<~JS)
      (() => {
        const strip = document.querySelector("[data-summary]");
        return { height: strip.getBoundingClientRect().height,
                 figure: parseFloat(getComputedStyle(strip.querySelector("b")).fontSize) };
      })()
    JS
    assert_operator look["height"], :<=, 46, look.inspect
    assert_operator look["figure"], :<=, 17, look.inspect
  end
end
