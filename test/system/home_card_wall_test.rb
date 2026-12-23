# frozen_string_literal: true

require "application_system_test_case"

# The cards behind the Home's logo (owner, 2026-12-23) are light at the top: a corner without cards, or a jump when the
# drift starts over, would show there.
class HomeCardWallTest < ApplicationSystemTestCase
  CARDS_AT_THE_TOP = <<~JS
    (() => {
      const band = document.querySelector("[data-home-brand]").getBoundingClientRect();
      const bare = (from) => ![...Array(16).keys()].some((n) =>
        document.elementsFromPoint(from + n * 4, band.top + 6).some((element) => element.closest(".hc-wall") && element.tagName === "IMG"));
      return [2, innerWidth / 2, innerWidth - 70].filter(bare).length === 0;
    })()
  JS
  MOMENTS = [0, 0.5, 0.999].freeze
  DRIFT = "document.getAnimations().find((animation) => animation.animationName === 'hc-drift')"

  [[1920, 900], [1440, 900], [1024, 768], [390, 844]].each do |width, height|
    test "at #{width} px cards fill the top of the band from the first moment to the last" do
      use_phone_viewport(width: width, height: height)
      visit root_path
      MOMENTS.each do |moment|
        page.execute_script("const d = #{DRIFT}; d.pause(); " \
                            "d.currentTime = d.effect.getTiming().duration * arguments[0]", moment)
        assert page.evaluate_script(CARDS_AT_THE_TOP), "bare at #{moment} of the drift"
      end
    end
  end

  test "the drift starts over where the pictures repeat, so nothing jumps" do
    visit root_path
    drift, period = page.evaluate_script(<<~JS)
      (() => {
        const d = #{DRIFT}; d.pause();
        const y = (part) => { d.currentTime = d.effect.getTiming().duration * part; const m = new DOMMatrix(getComputedStyle(document.querySelector(".hc-wall")).transform); return Math.hypot(m.e, m.f) };
        const start = y(0), end = y(0.9999);
        const images = [...document.querySelectorAll(".hc-wall img")];
        const again = images.findIndex((image, n) => n > 0 && image.src === images[0].src);
        return [end - start, images[again].offsetTop - images[0].offsetTop];
      })()
    JS
    assert_in_delta period, drift, 1.5
  end
end
