# frozen_string_literal: true

require "application_system_test_case"

# Owner on staging, 2026-12-11: on a phone, going from page to page through the menu (My events, Events, somewhere
# else) made every picture and banner blink. Coming back to a page seen before, Turbo drew its stored copy first and
# then the fresh page over it, so each picture was drawn twice. No page is shown from the stored copy on a link now
# (the Back button still uses it).
class PagesNoPreviewBlinkTest < ApplicationSystemTestCase
  test "coming back to a page through links never draws its stored copy first" do
    TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer), state: :registration_open)
    use_phone_viewport
    sign_in_as users(:player_one)
    visit events_path
    page.execute_script("window.__previews = 0;" \
                        "addEventListener('turbo:render', () => {  " \
                        "if (document.documentElement.hasAttribute('data-turbo-preview')) window.__previews += 1 })")

    [my_events_path, events_path, rankings_path, events_path, my_events_path].each do |path|
      page.execute_script("Turbo.visit(#{path.to_json})")
      assert_current_path path
      assert_no_selector "html[aria-busy]"
    end

    assert_equal 0, page.evaluate_script("window.__previews"), "a stored copy was drawn before the page"
  end

  # The list banner's 48 pictures are one element kept from page to page, never drawn again.
  test "the list banner's pictures stay the same element between My events and Events" do
    use_phone_viewport
    sign_in_as users(:player_one)
    visit events_path
    page.execute_script("document.getElementById('list-banner-art').dataset.kept = 'yes'")

    [my_events_path, events_path, my_events_path].each do |path|
      page.execute_script("Turbo.visit(#{path.to_json})")
      assert_current_path path
      assert_no_selector "html[aria-busy]"
      assert_selector "[data-list-header] #list-banner-art[data-kept=yes]", visible: :all
    end
  end
end
