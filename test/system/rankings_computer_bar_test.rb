# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-15: on a computer Rankings' search goes above the tabs; a phone keeps it where it was (see
# ListPagesComputerBarTest for the bar itself).
class RankingsComputerBarTest < ApplicationSystemTestCase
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
end
