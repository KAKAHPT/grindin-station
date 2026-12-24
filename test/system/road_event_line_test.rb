# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-24: a Road to Euro tournament says its tickets in one line of the registration card, without the logo:
# "1 Euro ticket · Road to Euro", the tickets in gold, between the count and the button, all on one left edge.
class RoadEventLineTest < ApplicationSystemTestCase
  LOCALES = %w[en pt es].freeze
  LOOK = <<~JS
    (() => { const card = document.querySelector("[data-registration]"), road = card.querySelector("[data-road-event]");
             const start = (el) => { const range = document.createRange(); range.selectNodeContents(el);
                                     return range.getBoundingClientRect().left; };
             const line = road.querySelector("p"), button = card.querySelector("a.btn, button.btn").getBoundingClientRect();
             const count = card.querySelector("[data-counters]");
             return { pictures: road.querySelectorAll("img").length, ground: getComputedStyle(road).backgroundColor,
                      gold: getComputedStyle(line.querySelector("b")).color,
                      lines: Math.round(line.getBoundingClientRect().height / parseFloat(getComputedStyle(line).lineHeight)),
                      edges: [start(count), start(line), button.left].map((x) => Math.round(x)),
                      ordered: count.getBoundingClientRect().bottom <= line.getBoundingClientRect().top &&
                               line.getBoundingClientRect().bottom <= button.top,
                      sideways: document.documentElement.scrollWidth - document.documentElement.clientWidth }; })()
  JS

  setup do
    @event = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                     state: :registration_open)
    @event.update_columns(road_ticket_count: 999, start_time: 5.days.from_now, end_time: 5.days.from_now + 8.hours) # rubocop:disable Rails/SkipsModelValidations
  end

  teardown { page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride") }

  [360, 390, 768, 1280].each do |width|
    test "the tickets are one plain line between the count and the button at #{width}, in every language" do
      if width < 640
        use_phone_viewport(width: width, height: 844)
      else
        page.driver.browser.manage.window.resize_to(width, 900)
      end
      LOCALES.each do |locale|
        visit play_event_path(@event.slug, locale: locale)
        assert_selector "[data-registration] [data-road-event] a.rd-go", text: "Road to Euro"
        assert_line page.evaluate_script(LOOK)
      end
    end
  end

  private

  def assert_line(look)
    assert_equal [0, "rgba(0, 0, 0, 0)", "rgb(233, 213, 140)"], look.values_at("pictures", "ground", "gold")
    assert_equal [1, true, 0], look.values_at("lines", "ordered", "sideways"), look.inspect
    assert_equal 1, look["edges"].uniq.size, look.inspect
  end
end
