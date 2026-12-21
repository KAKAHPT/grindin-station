# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-07: on a phone each group of /events (next up, tournaments, leagues) shows one event at a time in a
# row that swipes sideways; "See all" opens the whole group below. Owner, 2026-12-13: the row slides freely under the
# finger and stays wherever it is let go (half of one ticket and half of the next if so), and it never moves by itself;
# only the featured strip still does.
class EventsPhoneSlideTest < ApplicationSystemTestCase
  # See all beside the group's title: level with it, at its right, above the row; its colour.
  BESIDE = <<~JS
    (() => { const g = document.querySelector("[data-ticket-grid][data-controller~='autoslide']");
             const h = g.querySelector("h2").getBoundingClientRect(), b = g.querySelector("[data-slide-toggle]");
             const r = b.getBoundingClientRect(), mid = (x) => x.top + x.height / 2;
             return { level: Math.abs(mid(h) - mid(r)) < 4, right: r.left > h.left + 60 && r.right <= window.innerWidth,
                      above: r.bottom <= g.querySelector("[data-autoslide-target='track']").getBoundingClientRect().top,
                      colour: getComputedStyle(b).color }; })()
  JS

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

    # Owner on a phone, 2026-12-21: no dots under the row; See all sits at the title's right, a little greyer.
    assert_no_selector "[data-slide-dots], [data-autoslide-target='dot']", visible: :all
    beside = page.evaluate_script(BESIDE)
    assert beside["level"] && beside["right"] && beside["above"], beside.inspect
    assert_not_equal "rgb(255, 255, 255)", beside["colour"]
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
  # dark circle there).
  test "on a phone nothing in a row blurs what is behind it" do
    use_phone_viewport(width: 375, height: 812)
    visit events_path
    assert_selector "[data-ticket-grid][data-controller~='autoslide']"
    blurs = page.evaluate_script(<<~JS)
      [...document.querySelectorAll(".ev-slide [data-autoslide-target='track'] *")]
        .filter((el) => (getComputedStyle(el).backdropFilter || "none") !== "none").length
    JS
    assert_equal 0, blurs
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
