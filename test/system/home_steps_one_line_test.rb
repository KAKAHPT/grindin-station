# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-06: on a phone the landing's four steps (Points first, No rematches, Seats by history, Ties from the
# seed) wrapped over three lines; they sit on one line of four now, the number above the name. The How it works film
# of the phone is smaller (300 px wide at most).
class HomeStepsOneLineTest < ApplicationSystemTestCase
  STEPS = <<~JS
    [...document.querySelectorAll(".lp-steps button")].map((b) => {
      const r = b.getBoundingClientRect();
      // offsetTop: the picked step is lifted 2 px by a transform, still on the same line.
      return { top: b.offsetTop, left: r.left, right: r.right, height: b.offsetHeight };
    })
  JS

  [[390, "en"], [360, "pt"], [360, "es"]].each do |width, locale|
    test "on a #{width} px phone in #{locale} the four steps share one line inside the screen" do
      use_phone_viewport(width: width)
      visit root_path(locale: locale)
      assert_selector ".steps-on .lp-steps button", count: 4

      steps = page.evaluate_script(STEPS)
      assert_equal 1, steps.pluck("top").uniq.size, "one line: #{steps}"
      assert_equal 1, steps.pluck("height").uniq.size, "the same height: #{steps}"
      assert_operator steps.first["left"], :>=, 0
      assert_operator steps.last["right"], :<=, width
    end
  end

  test "the phone's How it works film is at most 300 px wide" do
    use_phone_viewport
    visit root_path
    assert_selector "[data-home-tour] video[data-side=player]"

    width = page.evaluate_script("document.querySelector('[data-home-tour] video').getBoundingClientRect().width")
    assert_operator width, :<=, 300
    assert_operator width, :>=, 260
  end
end
