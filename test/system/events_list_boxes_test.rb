# frozen_string_literal: true

require "application_system_test_case"

# Owner on a phone, 2026-12-21: in the /events List the rows sat inside one big box. Now each row is its own small box
# with room between them, and a Road to Euro qualifier's row shows the Euro mark: in its cover's top-left corner on a
# phone, as the ticket does, and beside the event's name on a computer.
class EventsListBoxesTest < ApplicationSystemTestCase
  LOOK = <<~JS
    (() => { const list = document.querySelector("[data-event-list]"), s = (el) => getComputedStyle(el);
             const rows = [...list.querySelectorAll("[data-event-row]")];
             const box = (el) => el.getBoundingClientRect();
             const marks = [...list.querySelectorAll("[data-road-mark]")].filter((m) => m.getClientRects().length > 0);
             const mark = marks[0], cover = mark && mark.closest("[data-row-cover]"), name = mark && mark.closest("h3");
             const mid = (r) => r.top + r.height / 2;
             return { ground: s(list).backgroundColor, shadow: s(list).boxShadow, blur: s(list).backdropFilter || "none",
                      lines: rows.map((row) => s(row).borderTopWidth).filter((w) => w !== "0px").length,
                      rowGround: s(rows[0]).backgroundColor,
                      gap: Math.round(box(rows[1]).top - box(rows[0]).bottom),
                      markInCorner: !!cover && box(mark).left - box(cover).left <= 12 && box(mark).top - box(cover).top <= 12 &&
                                    box(mark).right <= box(cover).right && box(mark).bottom <= box(cover).bottom,
                      markByName: !!name && box(mark).left >= box(name.querySelector("a")).right &&
                                  Math.abs(mid(box(mark)) - mid(box(name.querySelector("a")))) < 4,
                      marksSeen: marks.length }; })()
  JS

  setup do
    3.times do |i|
      event = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                      state: :registration_open)
      event.update_columns(name: "List Cup #{i}", road_ticket_count: (4 if i.zero?), # rubocop:disable Rails/SkipsModelValidations
                           start_time: (i + 3).days.from_now, end_time: (i + 3).days.from_now + 8.hours)
    end
  end

  [[390, 900], [1024, 900], [1280, 900]].each do |width, height|
    test "the list's rows are small boxes apart, the qualifier with its mark, at #{width}" do
      page.driver.browser.manage.window.resize_to(width, height)
      visit events_path(view: "list")
      assert_selector "[data-event-list] [data-event-row]", minimum: 2
      look = page.evaluate_script(LOOK)
      assert_includes ["rgba(0, 0, 0, 0)", "transparent"], look["ground"], look.inspect
      assert_equal "none", look["shadow"]
      assert_equal "none", look["blur"]
      assert_equal 0, look["lines"]
      assert_not_includes ["rgba(0, 0, 0, 0)", "transparent"], look["rowGround"]
      assert_operator look["gap"], :>=, 8
      assert_equal 1, look["marksSeen"], look.inspect
      # A phone: in the cover's top-left corner; a computer: beside the name, level with it (owner, the same evening:
      # on the small cover it could hardly be seen).
      assert look[width < 900 ? "markInCorner" : "markByName"], look.inspect
    end
  end
end
