# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-07: the circuits page has the same filters as the events page: the search and a Filters button on one
# row; the button opens the other filters in the drawer from the right (on a phone too since 2026-12-22).
class CircuitsFiltersFoldTest < ApplicationSystemTestCase
  test "on a computer the circuits filters open in the drawer from the right and stay open while filtering" do
    visit circuits_path

    button = find("[data-filter-fold-toggle]", text: I18n.t("filters.toggle"))
    assert_no_selector "form[data-filter-bar] select", visible: :visible

    button.click
    assert_selector ".filter-fold-panel[data-open]"
    assert_selector "form[data-filter-bar] select", visible: :visible, minimum: 3
    assert_selector "[data-filter-fold-shade]", visible: :visible
    position = page.evaluate_script("getComputedStyle(document.querySelector('.filter-fold-panel')).position")
    assert_equal "fixed", position

    # No flash while filtering (the bug fixed on the events page, 2026-12-07): the list is refreshed in place, so the
    # drawer is the very same element and never loses its open mark.
    page.execute_script(<<~JS)
      window.__drawer = document.querySelector(".filter-fold-panel");
      window.__drawerClosed = 0;
      new MutationObserver(() => {
        if (!document.querySelector(".filter-fold-panel")?.hasAttribute("data-open")) window.__drawerClosed += 1;
      }).observe(document.documentElement, { attributes: true, childList: true, subtree: true });
    JS
    find("form[data-filter-bar] select[name=sort] option:last-child").select_option
    assert_current_path(/sort=/)
    assert_selector ".filter-fold-panel[data-open]"
    state = page.evaluate_script("({ same: window.__drawer === document.querySelector('.filter-fold-panel'), " \
                                 "closed: window.__drawerClosed })")
    assert_equal({ "same" => true, "closed" => 0 }, state, "filtering redrew or closed the drawer")

    find("[data-filter-fold-close]").click
    assert_no_selector "form[data-filter-bar] select", visible: :visible
  end

  test "on a phone the circuits filters fold behind the Filters button" do
    use_phone_viewport(width: 375, height: 812)
    visit circuits_path

    assert_no_selector "form[data-filter-bar] select", visible: :visible
    find("[data-filter-fold-toggle]").click
    assert_selector "form[data-filter-bar] select", visible: :visible, minimum: 3
    assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth")
  end
end
