# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-15: on a computer Rankings' search goes above the tabs and Feed's Format and Organizer join its held
# bar; a phone keeps both where they were (see ListPagesComputerBarTest for the bar itself).
class RankingsFeedComputerBarTest < ApplicationSystemTestCase
  test "computer: Rankings puts its search above the tabs; a phone keeps it under them" do
    visit rankings_path
    above = page.evaluate_script("document.querySelector('.rk-search [type=search]').getBoundingClientRect().top < " \
                                 "document.querySelector('[data-rankings-tabs]').getBoundingClientRect().top")
    assert above

    use_phone_viewport
    visit rankings_path
    below = page.evaluate_script("document.querySelector('.rk-search [type=search]').getBoundingClientRect().top > " \
                                 "document.querySelector('[data-rankings-tabs]').getBoundingClientRect().top")
    assert below
  end

  test "computer: Feed's Format and Organizer sit in the held bar, drawn once; a phone keeps them by the composer" do
    visit feed_path

    assert_selector "[data-feed-quick] .feed-format-desk select[name=organizer]"
    assert_no_selector ".feed-format-main", visible: :visible

    use_phone_viewport
    visit feed_path
    assert_selector "form[data-feed-format] select[name=organizer]"
    assert_no_selector ".feed-format-desk", visible: :visible
  end
end
