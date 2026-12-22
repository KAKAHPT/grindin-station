# frozen_string_literal: true

require "application_system_test_case"

# Owner on a phone, 2026-12-22: the tournament page's Road card is only the logo, "This tournament gives N tickets to
# the Euro" in gold and See the Road to Euro under it: no box, no edge, no other text. Later that day: that line on one
# line, its letters smaller as the room asks, in every language and on every screen.
class RoadEventCardPlainTest < ApplicationSystemTestCase
  COUNTS = [12, 999].freeze
  LOCALES = %w[en pt es].freeze
  ONE_LINE = <<~JS
    (() => { const line = document.querySelector("[data-road-event] b.rd-big"), s = getComputedStyle(line);
             return { lines: Math.round(line.getBoundingClientRect().height / parseFloat(s.lineHeight)),
                      size: parseFloat(s.fontSize), text: line.textContent }; })()
  JS

  LOOK = <<~JS
    (() => { const card = document.querySelector("[data-road-event]"), s = getComputedStyle(card);
             const line = card.querySelector("b.rd-big"), logo = card.querySelector("img").getBoundingClientRect();
             const go = card.querySelector("a.rd-go").getBoundingClientRect(), big = line.getBoundingClientRect();
             return { ground: s.backgroundImage + " " + s.backgroundColor, shadow: s.boxShadow,
                      blur: s.backdropFilter || "none", border: s.borderTopWidth, line: getComputedStyle(line).color,
                      texts: card.querySelectorAll("p, .rd-eyebrow").length,
                      goUnder: go.top >= big.bottom, logoBeside: logo.right <= big.left,
                      sideways: document.documentElement.scrollWidth - document.documentElement.clientWidth }; })()
  JS

  setup do
    @event = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                     state: :registration_open)
    @event.update_columns(road_ticket_count: 4, start_time: 5.days.from_now, end_time: 5.days.from_now + 8.hours) # rubocop:disable Rails/SkipsModelValidations
  end

  teardown { page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride") }

  [[390, 844], [1280, 900]].each do |width, height|
    test "the Road card has no box and only its line and link, at #{width}" do
      page.driver.browser.manage.window.resize_to(width, height)
      visit play_event_path(@event.slug)
      assert_selector "[data-road-event] b.rd-big", text: "This tournament gives 4 tickets to the Euro"
      look = page.evaluate_script(LOOK)
      assert_equal "none rgba(0, 0, 0, 0)", look["ground"], look.inspect
      assert_equal "none", look["shadow"]
      assert_equal "none", look["blur"]
      assert_equal "0px", look["border"]
      assert_equal "rgb(233, 213, 140)", look["line"]
      assert_equal 0, look["texts"]
      assert look["goUnder"], look.inspect
      assert look["logoBeside"], look.inspect
      assert_equal 0, look["sideways"]
    end
  end

  [360, 390, 768, 1024, 1280].each do |width|
    test "the tickets line stays on one line at #{width}, in every language, up to 999 tickets" do
      if width < 640
        use_phone_viewport(width: width, height: 844)
      else
        page.driver.browser.manage.window.resize_to(width, 900)
      end
      COUNTS.each do |count|
        @event.update_columns(road_ticket_count: count) # rubocop:disable Rails/SkipsModelValidations
        LOCALES.each do |locale|
          visit play_event_path(@event.slug, locale: locale)
          assert_selector "[data-road-event] b.rd-big"
          line = page.evaluate_script(ONE_LINE)
          assert_equal 1, line["lines"], line.inspect
          assert_operator line["size"], :>=, 11, line.inspect
          assert_operator line["size"], :<=, 15, line.inspect
        end
      end
    end
  end
end
