# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-15, on the real site: on a refresh of /events the featured boxes jumped. They were drawn packed at
# the left until the row's script placed them (about 130 px further right), and the first box turned to the visitor
# at once. They must appear all in their places, and only then start taking turns.
class FeaturedRowNoJumpTest < ApplicationSystemTestCase
  TRACE = <<~JS
    window.__featTrace = []; const t0 = performance.now();
    const tick = () => {
      const row = document.querySelector("[data-feat-row]");
      const card = row && row.querySelector("[data-feat-card]");
      if (card) {
        const track = row.querySelector("[data-feat-track]");
        window.__featTrace.push({
          t: Math.round(performance.now() - t0),
          shown: getComputedStyle(track).visibility === "visible" && getComputedStyle(track).opacity !== "0",
          left: Math.round(card.getBoundingClientRect().left),
          facing: !!row.querySelector("[data-feat-card].on")
        });
      }
      if (performance.now() - t0 < 2500) requestAnimationFrame(tick);
    };
    requestAnimationFrame(tick);
  JS

  setup do
    3.times do |index|
      starts = (index + 1).days.from_now.change(hour: 10)
      event = Tournament.create!(name: "Steady #{index}", event_organizer: event_organizers(:standard_organizer),
                                 state: :draft, start_time: starts, end_time: starts + 1.day,
                                 address: "Rua Um, Porto", swiss_rounds_count: 5, top_cut_size: 16)
      event.update_columns(state: Tournament.states[:registration_open], featured: true) # rubocop:disable Rails/SkipsModelValidations
    end
    visit root_path
    @script = page.driver.browser.execute_cdp("Page.addScriptToEvaluateOnNewDocument", source: TRACE)["identifier"]
  end

  teardown do
    page.driver.browser.execute_cdp("Page.removeScriptToEvaluateOnNewDocument", identifier: @script) if @script
  end

  test "the boxes appear in their places and start turning only after a while" do
    visit events_path
    assert_selector "[data-feat-row].still"
    sleep 2.6
    trace = page.evaluate_script("window.__featTrace")
    shown = trace.select { it["shown"] }
    assert shown.any?, "the boxes never showed"

    final = shown.last["left"]
    jumped = shown.reject { (it["left"] - final).abs <= 2 }
    assert_empty jumped, "the boxes showed at #{jumped.pluck('left').uniq.inspect} before settling at #{final}"
    assert trace.none? { it["facing"] && it["t"] < 2000 }, "a box turned to the visitor as soon as the page showed"
  end
end
