# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-07: on a phone a circuit's name stays on one line (the font shrinks to fit), the title bands of its
# boxes are darker. Since 2026-12-08 (option B) the figures in "Circuit info" are raised near-black tiles and the box
# is a grey gradient. The colours apply on computers too.
class CircuitPagePhoneTest < ApplicationSystemTestCase
  setup do
    @circuit = circuits(:standard_circuit)
    @circuit.update!(name: "Circuito Nacional de Teste 2026")
    Tournament.create!(name: "Stage 1", event_organizer: event_organizers(:standard_organizer), circuit: @circuit,
                       state: :finished, start_time: 3.weeks.ago, end_time: 3.weeks.ago)
  end

  test "on a phone the circuit name fits one line and the info box is darker" do
    use_phone_viewport(width: 375, height: 812)
    visit circuit_path(@circuit)
    assert_selector ".cx-name h1", text: "Circuito Nacional de Teste 2026"
    assert_selector "[data-circuit-points] .cx-stats"

    look = page.evaluate_script(<<~JS)
      (() => {
        const h1 = document.querySelector(".cx-name h1");
        const bg = (sel) => getComputedStyle(document.querySelector(sel)).backgroundColor;
        return { fits: h1.scrollWidth <= h1.clientWidth + 1,
                 oneLine: (() => { const r = document.createRange(); r.selectNodeContents(h1);
                                   return new Set([...r.getClientRects()].filter((b) => b.width > 30).map((b) => Math.round(b.top))).size === 1; })(),
                 size: parseFloat(getComputedStyle(h1).fontSize),
                 title: bg("[data-circuit-points] > .card-title"), standings: bg("[data-circuit-standings] > .card-title"),
                 stats: getComputedStyle(document.querySelector("[data-circuit-points] .cx-tile")).backgroundImage,
                 info: getComputedStyle(document.querySelector("[data-circuit-points]")).backgroundImage };
      })()
    JS
    assert look["fits"], "the circuit name overflows its box"
    assert look["oneLine"], "the circuit name wraps"
    assert_operator look["size"], :<, 30, "the name did not shrink"
    assert_equal "rgb(32, 35, 40)", look["title"]
    assert_equal "rgb(32, 35, 40)", look["standings"]
    assert_includes look["stats"], "rgb(35, 39, 44)"
    assert_includes look["info"], "rgb(58, 64, 71)"
  end

  test "on a computer the info box has the same darker colours" do
    visit circuit_path(@circuit)
    assert_selector "[data-circuit-points] .cx-stats"
    bg = ->(sel) { page.evaluate_script("getComputedStyle(document.querySelector('#{sel}')).backgroundColor") }
    assert_equal "rgb(32, 35, 40)", bg.call("[data-circuit-points] > .card-title")
    image = ->(sel) { page.evaluate_script("getComputedStyle(document.querySelector('#{sel}')).backgroundImage") }
    assert_includes image.call("[data-circuit-points] .cx-tile"), "rgb(35, 39, 44)"
    assert_includes image.call("[data-circuit-points]"), "rgb(58, 64, 71)"
  end

  test "the standings are white: headers, places, names, initials and points (owner, 2026-12-08)" do
    @circuit.circuit_standings.create!(player: players(:player_one), points: 9, best_result: 9, events_count: 1,
                                       events_counted: 1, tiebreak: [1])
    @circuit.circuit_standings.create!(player: players(:player_two), points: 5, best_result: 5, events_count: 1,
                                       events_counted: 1, tiebreak: [2])
    use_phone_viewport(width: 375, height: 812)
    visit circuit_path(@circuit)
    assert_selector "[data-circuit-standings] tbody tr", count: 2
    colours = page.evaluate_script(<<~JS)
      [...document.querySelectorAll("[data-circuit-standings] th, [data-circuit-standings] td, " +
        "[data-circuit-standings] td a, [data-circuit-standings] [data-standings-initials]")]
        .filter((el) => el.offsetParent).map((el) => getComputedStyle(el).color)
    JS
    assert_equal ["rgb(255, 255, 255)"], colours.uniq
    weights = page.evaluate_script(
      "[...document.querySelectorAll('[data-circuit-standings] td a')].map((el) => getComputedStyle(el).fontWeight)"
    )
    assert_equal ["700"], weights.uniq, "the names are bold"
  end

  test "on a phone the registered count of the coming events is white (owner, 2026-12-08)" do
    Tournament.create!(name: "Stage 2", event_organizer: event_organizers(:standard_organizer), circuit: @circuit,
                       state: :registration_open, start_time: 3.weeks.from_now, end_time: 3.weeks.from_now + 8.hours)
    use_phone_viewport(width: 375, height: 812)
    visit circuit_path(@circuit)
    assert_selector "[data-circuit-coming-phone] .cxn-count", visible: :visible
    colours = page.evaluate_script(<<~JS)
      [...document.querySelectorAll("[data-circuit-coming-phone] .cxn-count, [data-circuit-coming-phone] .cxn-count b")]
        .map((el) => getComputedStyle(el).color)
    JS
    assert_equal ["rgb(255, 255, 255)"], colours.uniq
  end

  # Owner, 2026-12-11: no green dot with a halo before the next event's line (and no green edge on it).
  test "the next event line has no green dot" do
    use_phone_viewport(width: 375, height: 812)
    visit circuit_path(@circuit)
    assert_selector "[data-circuit-next]"

    look = page.evaluate_script(<<~JS)
      (() => {
        const line = document.querySelector("[data-circuit-next]");
        return { dot: getComputedStyle(line, "::before").content, edge: getComputedStyle(line).boxShadow,
                 left: parseFloat(getComputedStyle(line).paddingLeft) };
      })()
    JS
    assert_equal "none", look["dot"]
    assert_equal "none", look["edge"]
    assert_operator look["left"], :<=, 16
  end
end
