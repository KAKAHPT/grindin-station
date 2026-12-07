# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-07: on a phone a circuit's name stays on one line (the font shrinks to fit), the title bands of its
# boxes are darker, the big figures in "Circuit info" are near black, and the part under them is a little darker.
# The colours apply on computers too (owner, same day).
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
                 stats: bg("[data-circuit-points] .cx-stats"), info: bg("[data-circuit-points]") };
      })()
    JS
    assert look["fits"], "the circuit name overflows its box"
    assert look["oneLine"], "the circuit name wraps"
    assert_operator look["size"], :<, 30, "the name did not shrink"
    assert_equal "rgb(32, 35, 40)", look["title"]
    assert_equal "rgb(32, 35, 40)", look["standings"]
    assert_equal "rgb(22, 24, 27)", look["stats"]
    assert_equal "rgb(71, 77, 85)", look["info"]
  end

  test "on a computer the info box has the same darker colours" do
    visit circuit_path(@circuit)
    assert_selector "[data-circuit-points] .cx-stats"
    bg = ->(sel) { page.evaluate_script("getComputedStyle(document.querySelector('#{sel}')).backgroundColor") }
    assert_equal "rgb(32, 35, 40)", bg.call("[data-circuit-points] > .card-title")
    assert_equal "rgb(22, 24, 27)", bg.call("[data-circuit-points] .cx-stats")
    assert_equal "rgb(71, 77, 85)", bg.call("[data-circuit-points]")
  end
end
