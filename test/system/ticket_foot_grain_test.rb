# frozen_string_literal: true

require "application_system_test_case"

# The foot of an event ticket (registered count, save, View event, Register) is a grey that eases downwards under a
# light paper grain, with no line on top (owner's option E3, 2026-12-10). The buttons keep their own look, and a
# ticket with less text than its neighbours has no empty band between its text and the foot: the body stretches.
class TicketFootGrainTest < ApplicationSystemTestCase
  test "a ticket's foot has the grain over a grey fall" do
    visit events_path
    assert_selector "[data-upcoming-event] .lp-evr-stub .btn"

    look = page.evaluate_script(<<~JS)
      (() => {
        const stub = document.querySelector("[data-upcoming-event] .lp-evr-stub");
        const s = getComputedStyle(stub);
        return { image: s.backgroundImage, border: s.borderTopWidth };
      })()
    JS
    assert_includes look["image"], "svg", look.inspect
    assert_includes look["image"], "linear-gradient", look.inspect
    assert_equal "0px", look["border"]
  end

  test "no empty band between a ticket's text and its foot" do
    visit events_path
    assert_selector ".lp-evr .lp-evr-stub"

    gaps = page.evaluate_script(<<~JS)
      [...document.querySelectorAll(".lp-evr")].map((t) => {
        const bd = t.querySelector(".lp-evr-bd").getBoundingClientRect();
        return Math.round(t.querySelector(".lp-evr-stub").getBoundingClientRect().top - bd.bottom);
      })
    JS
    assert gaps.all? { |gap| gap <= 1 }, gaps.inspect
  end
end
