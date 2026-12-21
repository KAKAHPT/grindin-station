# frozen_string_literal: true

require "application_system_test_case"

# Owner on a phone, 2026-12-21: in the /events List the rows sat inside one big box. Now each row is its own small box
# with room between them, and a Road to Euro qualifier's row shows the Euro mark in its cover's top-left corner, as
# the ticket does.
class EventsListBoxesTest < ApplicationSystemTestCase
  LOOK = <<~JS
    (() => { const list = document.querySelector("[data-event-list]"), s = (el) => getComputedStyle(el);
             const rows = [...list.querySelectorAll("[data-event-row]")];
             const box = (el) => el.getBoundingClientRect();
             const mark = list.querySelector("[data-road-mark]"), cover = mark && mark.closest("[data-row-cover]");
             return { ground: s(list).backgroundColor, shadow: s(list).boxShadow, blur: s(list).backdropFilter || "none",
                      lines: rows.map((row) => s(row).borderTopWidth).filter((w) => w !== "0px").length,
                      rowGround: s(rows[0]).backgroundColor,
                      gap: Math.round(box(rows[1]).top - box(rows[0]).bottom),
                      markInCorner: !!cover && box(mark).left - box(cover).left <= 12 && box(mark).top - box(cover).top <= 12 &&
                                    box(mark).right <= box(cover).right && box(mark).bottom <= box(cover).bottom }; })()
  JS

  setup do
    3.times do |i|
      event = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                      state: :registration_open)
      event.update_columns(name: "List Cup #{i}", road_ticket_count: (4 if i.zero?), # rubocop:disable Rails/SkipsModelValidations
                           start_time: (i + 3).days.from_now, end_time: (i + 3).days.from_now + 8.hours)
    end
  end

  [[390, 900], [1280, 900]].each do |width, height|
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
      assert look["markInCorner"], look.inspect
    end
  end
end
