# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-07: View event and Register side by side filled the whole foot of a ticket. They are a little
# narrower now, with air on each side and between them.
class TicketButtonsTest < ApplicationSystemTestCase
  test "view event and register sit inside the ticket's foot with room on each side and between them" do
    visit events_path
    assert_selector "[data-upcoming-event] a[data-register]"
    box = page.evaluate_script(<<~JS)
      (() => {
        const act = document.querySelector("[data-upcoming-event] a[data-register]").parentElement;
        const stub = act.parentElement.getBoundingClientRect();
        const [a, b] = [...act.children].map((el) => el.getBoundingClientRect());
        return { left: a.left - stub.left, right: stub.right - b.right, gap: b.left - a.right };
      })()
    JS
    assert_operator box["left"], :>=, 28
    assert_operator box["right"], :>=, 28
    assert_operator box["gap"], :>=, 10
  end

  # Owner, 2026-12-07: under the banner the ticket faded into a mid grey; it now fades into a much darker grey, while
  # the foot with the buttons keeps its lighter grey.
  test "a ticket's banner fades into a darker grey, the foot keeps its lighter grey" do
    visit events_path
    assert_selector "[data-upcoming-event] .lp-evr-stub"
    colours = page.evaluate_script(<<~JS)
      (() => {
        const t = document.querySelector("[data-upcoming-event]");
        const rgb = (el) => getComputedStyle(el).backgroundColor.match(/[0-9]+/g).slice(0, 3).map(Number);
        const bd = getComputedStyle(t.querySelector(".lp-evr-bd")).backgroundImage.match(/[0-9]+/g).slice(-3).map(Number);
        return [rgb(t), rgb(t.querySelector(".lp-evr-stub")), bd];
      })()
    JS
    body, foot, edge = colours
    assert_operator edge.max, :<=, 36, "darker still right above the foot: #{colours.inspect}"
    assert_operator body.max, :<=, 66, colours.inspect
    assert_operator foot.max, :>=, 85, colours.inspect
  end
end
