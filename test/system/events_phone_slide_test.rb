# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-07: on a phone each group of /events (next up, tournaments, leagues) shows one event at a time in a
# row that swipes sideways; "See all" opens the whole group below. Owner, 2026-12-13: the row slides freely under the
# finger and stays wherever it is let go (half of one ticket and half of the next if so), and it never moves by itself;
# only the featured strip still does.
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

    group = find("[data-ticket-grid][data-controller~='autoslide']", match: :first)
    assert_equal "false", group["data-autoslide-auto-value"], "the row never moves by itself"
    track = "[data-ticket-grid][data-controller~='autoslide'] [data-autoslide-target='track']"
    assert page.evaluate_script("(() => { const t = document.querySelector(\"#{track}\"); " \
                                "return t.scrollWidth > t.clientWidth + 50 && " \
                                "t.children[0].getBoundingClientRect().width >= t.clientWidth - 2; })()"),
           "one ticket fills the row and the others wait to the side"
    assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth")

    # Dots under the ticket: one per event, the long one marks the event on screen.
    # The tickets shown: a computer's extra Upcoming tickets (.desk-extra) are in the row but hidden on a phone.
    tickets = page.evaluate_script("Array.prototype.filter.call(document.querySelector(\"#{track}\").children, " \
                                   "function (c) { return c.getClientRects().length > 0; }).length")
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

  test "on a phone the row stops wherever it is let go, and stays there" do
    use_phone_viewport(width: 375, height: 812)
    visit events_path
    track = "[data-ticket-grid][data-controller~='autoslide'] [data-autoslide-target='track']"
    assert_selector track
    assert_equal "none", page.evaluate_script("getComputedStyle(document.querySelector(\"#{track}\")).scrollSnapType")
    half = page.evaluate_script("(() => { const t = document.querySelector(\"#{track}\"); " \
                                "t.scrollTo({ left: Math.round(t.clientWidth / 2) }); return t.scrollLeft; })()")
    assert_operator half, :>, 0
    sleep 1.2 # long enough for a snap or a timer to move it
    assert_equal half, page.evaluate_script("document.querySelector(\"#{track}\").scrollLeft"),
                 "half of one ticket and half of the next stay on screen"
  end

  # Owner, 2026-12-13: the row stuttered on an iPhone. Nothing in it is a live blur (the share button's glass is a plain
  # dark circle there) and the dots follow the row once per frame, never forcing a layout on every scroll event.
  test "on a phone nothing in a row blurs what is behind it, and the dots still follow the row" do
    use_phone_viewport(width: 375, height: 812)
    visit events_path
    group = find("[data-ticket-grid][data-controller~='autoslide']", match: :first)
    blurs = page.evaluate_script(<<~JS)
      [...document.querySelectorAll(".ev-slide [data-autoslide-target='track'] *")]
        .filter((el) => (getComputedStyle(el).backdropFilter || "none") !== "none").length
    JS
    assert_equal 0, blurs

    page.execute_script(<<~JS)
      const t = document.querySelector("[data-ticket-grid][data-controller~='autoslide'] [data-autoslide-target='track']");
      t.scrollTo({ left: t.children[2].offsetLeft - t.children[0].offsetLeft });
    JS
    group.assert_selector "[data-autoslide-target='dot']:nth-child(3).on"
    group.assert_selector "[data-autoslide-target='dot'].on", count: 1
  end

  # Since 2026-12-15 a screen of 1280 px and up shows each group as one sliding row (events_computer_rows_test).
  test "on a tablet the groups stay a grid, with no See all button" do
    page.current_window.resize_to(1024, 900)
    visit events_path

    assert_no_selector "[data-slide-toggle]", visible: :visible
    assert page.evaluate_script("(() => { const t = document.querySelector(\"[data-autoslide-target='track']\"); " \
                                "return t.scrollWidth <= t.clientWidth + 2; })()")
  ensure
    page.current_window.resize_to(1280, 960)
  end
end
