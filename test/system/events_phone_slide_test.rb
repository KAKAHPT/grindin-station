# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-07: on a phone each group of /events (next up, tournaments, leagues) shows one event at a time in a
# row that swipes sideways and moves on by itself every 10 seconds; "See all" opens the whole group below.
class EventsPhoneSlideTest < ApplicationSystemTestCase
  setup do
    3.times do |i|
      tournament = TournamentBuilder.build(players: 2, organizer: event_organizers(:standard_organizer),
                                           state: :registration_open)
      tournament.update_columns(name: "Slide Cup #{i}", slug: "slide-cup-#{i}", start_time: (i + 2).days.from_now, # rubocop:disable Rails/SkipsModelValidations
                                end_time: (i + 3).days.from_now)
    end
  end

  test "on a phone a group shows one event per screen and See all opens the rest below" do
    use_phone_viewport(width: 375, height: 812)
    visit events_path

    group = find("[data-ticket-grid][data-controller='autoslide']", match: :first)
    assert_equal "10000", group["data-autoslide-interval-value"]
    track = "[data-ticket-grid][data-controller='autoslide'] [data-autoslide-target='track']"
    assert page.evaluate_script("(() => { const t = document.querySelector(\"#{track}\"); " \
                                "return t.scrollWidth > t.clientWidth + 50 && " \
                                "t.children[0].getBoundingClientRect().width >= t.clientWidth - 2; })()"),
           "one ticket fills the row and the others wait to the side"
    assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth")

    # Dots under the ticket: one per event, the long one marks the event on screen.
    tickets = page.evaluate_script("document.querySelector(\"#{track}\").children.length")
    assert_equal tickets, group.all("[data-autoslide-target='dot']").size
    group.assert_selector "[data-autoslide-target='dot'].on", count: 1
    page.execute_script("(() => { const t = document.querySelector(\"#{track}\"); " \
                        "t.scrollTo({ left: t.clientWidth + 12 }); })()")
    group.assert_selector "[data-autoslide-target='dot']:nth-child(2).on"

    button = group.find("[data-slide-toggle]")
    button.click
    assert_equal "true", button["aria-expanded"]
    assert page.evaluate_script("(() => { const t = document.querySelector(\"#{track}\"); " \
                                "const top = (i) => t.children[i].getBoundingClientRect().top; " \
                                "return t.scrollWidth <= t.clientWidth + 2 && top(1) > top(0); })()"),
           "the tickets stack below"
    group.assert_no_selector "[data-slide-dots]", visible: :visible
  end

  test "on a computer the groups stay a grid, with no See all button" do
    visit events_path

    assert_no_selector "[data-slide-toggle]", visible: :visible
    assert page.evaluate_script("(() => { const t = document.querySelector(\"[data-autoslide-target='track']\"); " \
                                "return t.scrollWidth <= t.clientWidth + 2; })()")
  end
end
