# frozen_string_literal: true

require "application_system_test_case"

# The event ticket, owner's option C1 (2026-12-13): no View event or Register; a tap anywhere on the ticket opens the
# event, while its share and save buttons keep their own taps. The foot has no line above it and no ground of its own:
# the city in large white letters with the date under it, the players and the save button at the right. A long city is
# cut short and a large count keeps its room, so nothing breaks (owner, same day).
class TicketButtonsTest < ApplicationSystemTestCase
  # Inside the ticket, the city cut short, the date clear of the count, the name inside the cover.
  FIT = <<~JS
    ((sel) => { const t = document.querySelector(sel), r = t.getBoundingClientRect();
                const inside = [...t.querySelectorAll("[data-ticket-foot] *, .lp-evr-ovl *")]
                  .filter((el) => el.getClientRects().length && !el.closest(".truncate, .lp-evr-t"))
                  .every((el) => { const b = el.getBoundingClientRect();
                    return b.left >= r.left - 0.5 && b.right <= r.right + 0.5; });
                const city = t.querySelector("[data-ticket-city] .truncate");
                const count = t.querySelector("[data-ticket-count]").getBoundingClientRect();
                const date = t.querySelector("[data-ticket-date]").getBoundingClientRect();
                const title = t.querySelector(".lp-evr-ovl").getBoundingClientRect();
                return [inside, city.scrollWidth > city.clientWidth, date.right <= count.left,
                        title.top >= t.querySelector(".lp-evr-cov").getBoundingClientRect().top]; })(arguments[0])
  JS

  test "a tap on the cover or the foot opens the event" do
    event = events(:medium_tournament)
    [".lp-evr-cov", "[data-ticket-date]"].each do |part|
      visit events_path(view: "grid")
      point = spot(event, part)
      assert point["hit"], "a tap on #{part} lands on the ticket's link"
      page.driver.browser.action.move_to_location(point["x"], point["y"]).click.perform
      assert_current_path play_event_path(event.slug)
    end
  end

  test "the save button keeps its own tap and leaves the ticket where it is" do
    event = events(:medium_tournament)
    sign_in_as users(:player_one)
    visit events_path(view: "grid")
    button = "[data-upcoming-event='#{event.slug}'] [data-ticket-foot] [data-save-event] button"
    find(button).click
    assert_selector "#{button}[aria-pressed=true]"
    assert_current_path events_path(view: "grid")
  end

  test "the foot has no line above it and no ground of its own, the city large and white" do
    events(:medium_tournament).update!(address: "Rua Augusta 100, Lisboa")
    visit events_path(view: "grid")
    assert_selector "[data-upcoming-event] [data-ticket-foot] [data-ticket-city]"
    look = page.evaluate_script(<<~JS)
      (() => { const f = document.querySelector("[data-ticket-city]").closest("[data-ticket-foot]"), s = getComputedStyle(f);
               const city = getComputedStyle(f.querySelector("[data-ticket-city]"));
               return [s.borderTopWidth, s.backgroundColor, s.backgroundImage, city.color, parseFloat(city.fontSize) >= 15]; })()
    JS
    assert_equal ["0px", "rgba(0, 0, 0, 0)", "none", "rgb(255, 255, 255)", true], look
  end

  test "a long city and a large count stay inside the ticket on a phone and on a computer" do
    event = events(:medium_tournament)
    city = "Vila Nova de Santo André do Alto Alentejo Litoral e da Serra de São Mamede"
    event.update!(address: "Rua Principal 1, #{city}",
                  maximum_participants: 1024,
                  name: "The Very Long Name of a Championship That Goes On and On Across the Whole Ticket")
    [[390, 844], [1280, 900]].each do |width, height|
      page.driver.browser.manage.window.resize_to(width, height)
      visit events_path(view: "grid")
      # The copy that shows at this width: a computer's Upcoming row repeats it (.desk-extra) and hides the later one.
      hidden_copy = width < 1280 ? ".desk-extra" : ".desk-dup"
      ticket = "[data-upcoming-event='#{event.slug}']:not(#{hidden_copy})"
      assert_selector "#{ticket} [data-ticket-foot]"
      assert_equal [true, true, true, true], fit(ticket), "at #{width} px"
    end
  ensure
    page.driver.browser.manage.window.resize_to(1280, 960)
  end

  test "the cover is clipped, so the banner's hover zoom cannot show under the shade" do
    use_phone_viewport
    visit events_path
    assert_selector "[data-upcoming-event] .lp-evr-cov"
    cover = "document.querySelector('[data-upcoming-event] .lp-evr-cov')"
    assert_equal "hidden", page.evaluate_script("getComputedStyle(#{cover}).overflow")
  end

  private

  def fit(ticket)
    page.evaluate_script(FIT, ticket)
  end

  # A point on the ticket's part clear of its links and buttons, and whether a tap there reaches the ticket's link.
  def spot(event, part)
    page.evaluate_script(<<~JS)
      (() => { const t = document.querySelector("[data-upcoming-event='#{event.slug}']");
               t.scrollIntoView({ block: "center" });
               const r = t.querySelector("#{part}").getBoundingClientRect(), x = r.left + 30, y = r.top + 12;
               return { x: Math.round(x), y: Math.round(y),
                        hit: document.elementFromPoint(x, y)?.matches("[data-ticket-hit]") }; })()
    JS
  end
end
