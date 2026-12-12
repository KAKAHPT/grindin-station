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
  # the foot with the buttons keeps its lighter grey. New look (owner's pick A for lists, 2026-12-12): the ticket is a
  # glass box (rgb(30 34 39 / 0.82)) with no fade of its own under the banner, and the foot a lighter #41474f.
  test "a ticket is a glass box and the foot keeps its lighter grey" do
    visit events_path(view: "grid")
    assert_selector "[data-upcoming-event] .lp-evr-stub"
    colours = page.evaluate_script(<<~JS)
      (() => {
        const t = document.querySelector("[data-upcoming-event]");
        const style = (el) => getComputedStyle(el);
        return [style(t).backgroundColor, style(t.querySelector(".lp-evr-bd")).backgroundImage,
                style(t.querySelector(".lp-evr-stub")).backgroundColor];
      })()
    JS
    assert_equal ["rgba(30, 34, 39, 0.82)", "none", "rgb(65, 71, 79)"], colours
  end
end
