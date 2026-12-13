# frozen_string_literal: true

# System tests: an action that comes back to the same page keeps the page where it was (owner, 2026-12-13). Mark the
# control, put it under the middle of the screen, act, then assert_kept_place: the same body (refreshed in place, not
# loaded again) and the same scroll.
module KeepPlace
  private

  def scroll_to_and_mark(selector)
    page.execute_script(<<~JS, selector)
      [...document.querySelectorAll(arguments[0])].find((e) => e.getClientRects().length).dataset.keepMark = "x";
    JS
    place("[data-keep-mark]")
  end

  def place(selector)
    page.execute_script(<<~JS, selector)
      const el = document.querySelector(arguments[0]);
      window.scrollTo(0, window.scrollY + el.getBoundingClientRect().top - window.innerHeight * 0.55);
      window.__body = document.body;
    JS
    @kept_y = page.evaluate_script("window.scrollY")
    assert_operator @kept_y, :>, 40, "the page is not scrolled down"
  end

  def assert_kept_place
    sleep 0.5
    assert page.evaluate_script("window.__body === document.body"), "the page was loaded again"
    assert_in_delta @kept_y, page.evaluate_script("window.scrollY"), 3, "the page moved"
  end
end
