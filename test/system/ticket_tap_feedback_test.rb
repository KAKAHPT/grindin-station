# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-13: on a phone, after a tap on a ticket nothing showed that the tap was taken while the event page
# loaded. A finished tap (a click, never a press that turns into a slide) grows the ticket a hair and rings it in
# faint light until the next page shows; very subtle, only to be felt. The press itself still leaves it still
# (2026-12-07, the groups slide sideways).
class TicketTapFeedbackTest < ApplicationSystemTestCase
  setup do
    @tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                          state: :registration_open)
    @ticket = "[data-upcoming-event='#{@tournament.slug}']"
  end

  test "on a phone a tapped ticket grows a little and rings in light while the event page loads" do
    use_phone_viewport(width: 390, height: 844)
    visit events_path
    assert_selector @ticket
    # Hold the next page back, so the ticket is seen while it loads.
    page.execute_script(<<~JS)
      document.addEventListener("turbo:before-fetch-request", (event) => event.preventDefault(), { once: true });
    JS
    page.execute_script("document.querySelector(\"#{@ticket} a[data-ticket-hit]\").click()")

    assert_selector "#{@ticket}[data-tapped]"
    sleep 0.3 # the growth ends
    scale = page.evaluate_script("new DOMMatrix(getComputedStyle(document.querySelector(\"#{@ticket}\")).transform).a")
    assert_in_delta 1.012, scale, 0.003, "the ticket grows a hair, only to be felt"
    assert_equal "solid", page.evaluate_script("getComputedStyle(document.querySelector(\"#{@ticket}\")).outlineStyle")
    assert_equal 1, page.all("[data-tapped]").size, "only the tapped ticket"
  end

  test "the mark leaves the stored copy, so coming back shows the ticket as it was" do
    use_phone_viewport(width: 390, height: 844)
    visit events_path
    find("#{@ticket} a[data-ticket-hit]", visible: :all).execute_script("this.click()")
    assert_current_path play_event_path(@tournament.slug)
    page.go_back
    assert_selector @ticket
    assert_no_selector "[data-tapped]"
  end

  test "on a computer a click changes nothing on the ticket" do
    page.driver.browser.manage.window.resize_to(1280, 900)
    visit events_path
    page.execute_script(<<~JS)
      document.addEventListener("turbo:before-fetch-request", (event) => event.preventDefault(), { once: true });
    JS
    page.execute_script("document.querySelector(\"#{@ticket} a[data-ticket-hit]\").click()")
    sleep 0.3
    assert_equal "none", page.evaluate_script("getComputedStyle(document.querySelector(\"#{@ticket}\")).outlineStyle")
  end
end
