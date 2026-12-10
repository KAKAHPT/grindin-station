# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-10: on a computer Organizer mode's left menu follows the page down a long list, so Tournaments,
# Leagues and Settings stay a click away without going back to the top.
class OrganizerSidebarFollowsTest < ApplicationSystemTestCase
  teardown { page.driver.browser.manage.window.resize_to(1280, 960) } # back to the size the other tests expect

  test "the left menu stays in view while the page goes down" do
    12.times { TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer)) }
    page.driver.browser.manage.window.resize_to(1440, 700)
    sign_in_as users(:organizer_user)
    visit organizer_tournaments_path
    assert_selector "[data-organizer-sidebar]"

    # Down to the end of the list (the menu stops with it, above the footer).
    page.execute_script(<<~JS)
      const list = document.querySelector("[data-organizer-sidebar]").parentElement.getBoundingClientRect();
      window.scrollTo({ top: window.scrollY + list.bottom - window.innerHeight, behavior: "instant" });
    JS
    assert_operator page.evaluate_script("window.scrollY"), :>, 300, "the list is long enough to scroll"
    top = page.evaluate_script("document.querySelector('[data-organizer-sidebar]').getBoundingClientRect().top")
    assert_in_delta 76, top, 2, "the menu sits under the top bar while the page goes down"
  end
end
