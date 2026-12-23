# frozen_string_literal: true

require "application_system_test_case"

class TicketBlockTest < ApplicationSystemTestCase
  # Owner, 2026-12-13: the organizer, the city and the date read as one block (their symbols on one left edge, evenly
  # spaced); the players end the date's line. Since 2026-12-23 the save mark is on the cover, left of share: the bare
  # bookmark, no ring; and the players' number is about as large as the limit after it, bold and white.
  test "organizer, city and date are one block; the players end the date's line; the bare bookmark is beside share" do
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
                 const date = mid(box("[data-ticket-date]")), save = t.querySelector(".lp-evr-cov .save-btn");
                 const s = getComputedStyle(save), b = save.getBoundingClientRect(), share = box(".share-btn");
                 const count = box("[data-ticket-count]"), number = getComputedStyle(t.querySelector("[data-ticket-count] b"));
                 return [new Set(marks).size, Math.abs((city - org) - (date - city)) <= 3,
                         Math.abs(mid(count) - date) <= 1, r.right - count.right <= 18,
                         Math.abs(mid(b) - mid(share)) <= 1, b.right <= share.left && share.left - b.right <= 8,
                         s.backgroundColor, s.borderTopWidth, number.color, parseFloat(number.fontSize) <= 16]; })()
      JS
      assert_equal [1, true, true, true, true, true, "rgba(0, 0, 0, 0)", "0px", "rgb(255, 255, 255)", true], look,
                   "at #{width} px"
    end
  ensure
    page.driver.browser.manage.window.resize_to(1280, 960)
  end

  # Owner, 2026-12-23: share lost its circle, so both are the symbol alone, the same size and a little see-through.
  test "save and share on the cover are the same kind of bare symbol" do
    visit events_path(view: "grid")
    assert_selector ".lp-evr-cov .share-btn"
    looks = page.evaluate_script(<<~JS)
      [".save-btn", ".share-btn"].map((name) => {
        const button = document.querySelector(`.lp-evr-cov ${name}`), own = getComputedStyle(button);
        return [own.backgroundColor, own.borderTopWidth, own.color, button.querySelector("svg").getBoundingClientRect().width] })
    JS
    assert_equal [["rgba(0, 0, 0, 0)", "0px", "rgba(255, 255, 255, 0.72)", 20]], looks.uniq
  end

  # Owner, 2026-12-13: the open registration in gold; the viewer's Registered, amber then, in
  # the green of a circuit's Running since 2026-12-23.
  test "an open registration reads in gold and Registered in light green on the ticket" do
    open_event = events(:medium_tournament) # registration open
    mine = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                   state: :registration_open)
    user = User.create!(name: "Ticket Tone", email_address: "ticket-tone@example.com", password: "password123")
    Registrations::Enroll.call(event: mine, player: user.player)
    sign_in_as user
    visit events_path(view: "grid")
    open_state = "[data-upcoming-event='#{open_event.slug}'] .lp-evr-state[data-tone=open]"
    registered = "[data-upcoming-event='#{mine.slug}'] [data-ticket-foot] [data-registered]"
    assert_selector open_state
    assert_selector registered
    colour = ->(sel) { page.evaluate_script("getComputedStyle(document.querySelector(#{sel.to_json})).color") }
    assert_equal "rgb(251, 191, 36)", colour.call(open_state)
    assert_equal "rgb(148, 201, 168)", colour.call(registered)
  end
end
