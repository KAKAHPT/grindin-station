# frozen_string_literal: true

require "application_system_test_case"

# An event ticket leans only a little towards the mouse (owner, 2026-12-10: it leaned too much and seemed to run
# away from the pointer). With the mouse at a corner the side under it comes towards the reader, never away, and the
# lean stays within two degrees each way.
class TicketTiltTest < ApplicationSystemTestCase
  # CI's headless Chrome on Linux has no mouse, so "(hover: hover) and (pointer: fine)" never matches there and the
  # tickets never tilt; the page is told it has one, before its scripts run, and the browser is put back afterwards.
  setup do
    @mouse = page.driver.browser.execute_cdp("Page.addScriptToEvaluateOnNewDocument", source: <<~JS)["identifier"]
      const realMatchMedia = window.matchMedia.bind(window);
      window.matchMedia = (query) => /hover: hover|pointer: fine/.test(query)
        ? { matches: true, media: query, onchange: null, addEventListener() {}, removeEventListener() {},
            addListener() {}, removeListener() {} }
        : realMatchMedia(query);
    JS
  end

  teardown do
    page.driver.browser.execute_cdp("Page.removeScriptToEvaluateOnNewDocument", identifier: @mouse) if @mouse
  end

  test "a ticket leans a little towards the mouse" do
    visit events_path
    assert_selector ".lp-evr.tilt"

    angles = page.evaluate_script(<<~JS)
      (() => {
        const t = document.querySelector(".lp-evr.tilt");
        const box = t.getBoundingClientRect();
        t.dispatchEvent(new MouseEvent("mousemove", { clientX: box.right - 1, clientY: box.top + 1, bubbles: true }));
        const m = t.style.transform.match(/rotateX\\((-?[\\d.]+)deg\\) rotateY\\((-?[\\d.]+)deg\\)/);
        return [parseFloat(m[1]), parseFloat(m[2])];
      })()
    JS
    rotate_x, rotate_y = angles
    assert_operator rotate_x, :<, 0, "the top under the mouse comes forward: #{angles.inspect}"
    assert_operator rotate_y, :<, 0, "the right side under the mouse comes forward: #{angles.inspect}"
    assert angles.all? { |deg| deg.abs <= 2 }, angles.inspect
  end
end
