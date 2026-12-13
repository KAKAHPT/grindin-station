# frozen_string_literal: true

require "application_system_test_case"

class TicketBlockTest < ApplicationSystemTestCase
  # Owner, 2026-12-13: the organizer, the city and the date read as one block (their symbols on one left edge, evenly
  # spaced); the players sit on the date's line; the save mark is the bare bookmark, no ring, bottom-right.
  test "organizer, city and date are one block; players and the bare bookmark sit on the date's line" do
    events(:medium_tournament).update!(address: "Rua Augusta 100, Lisboa")
    [[390, 844], [1280, 900]].each do |width, height|
      page.driver.browser.manage.window.resize_to(width, height)
      visit events_path(view: "grid")
      ticket = "[data-upcoming-event='#{events(:medium_tournament).slug}']"
      assert_selector "#{ticket} [data-ticket-city]"
      look = page.evaluate_script(<<~JS)
        (() => { const t = document.querySelector("#{ticket}"), r = t.getBoundingClientRect();
                 const box = (s) => t.querySelector(s).getBoundingClientRect(), mid = (b) => b.top + b.height / 2;
                 const marks = [".lp-evr-org > :first-child", "[data-ticket-city] > svg", "[data-ticket-date] > svg"]
                   .map((s) => Math.round(box(s).left));
                 const org = mid(box(".lp-evr-org")), city = mid(box("[data-ticket-city]"));
                 const date = mid(box("[data-ticket-date]")), save = t.querySelector("[data-ticket-foot] .save-btn");
                 const s = getComputedStyle(save), b = save.getBoundingClientRect();
                 return [new Set(marks).size, Math.abs((city - org) - (date - city)) <= 3,
                         Math.abs(mid(box("[data-ticket-count]")) - date) <= 1, Math.abs(mid(b) - date) <= 1,
                         r.right - b.right <= 16, s.backgroundColor, s.boxShadow]; })()
      JS
      assert_equal [1, true, true, true, true, "rgba(0, 0, 0, 0)", "none"], look, "at #{width} px"
    end
  ensure
    page.driver.browser.manage.window.resize_to(1280, 960)
  end
end
