# frozen_string_literal: true

require "application_system_test_case"

# Organizer mode's menu in the new look (owner's option A "vidro, barra", 2026-12-13, without the white bar before the
# open page): the side panels' dark glass, the open page a faint white, the + a glass circle, the counts at the right.
class OrganizerMenuGlassTest < ApplicationSystemTestCase
  GLASS = "rgba(24, 27, 31, 0.92)"
  MENU_LOOK = <<~JS
    (() => {
      const nav = document.querySelector("[data-organizer-sidebar]");
      const on = nav.querySelector("a[aria-current='page']");
      const plus = nav.querySelector("[data-sidebar-new]");
      const count = nav.querySelector("[data-sidebar-count]");
      const s = (e) => getComputedStyle(e);
      return { nav: s(nav).backgroundColor, on_bg: s(on).backgroundColor, on_shadow: s(on).boxShadow,
               plus: [s(plus).width, s(plus).borderTopLeftRadius, s(plus).backgroundColor],
               count_gap: plus.getBoundingClientRect().left - count.getBoundingClientRect().right };
    })()
  JS

  setup { sign_in_as(users(:organizer_user)) }

  test "the phone drawer is dark glass and the open page has no white bar" do
    use_phone_viewport(width: 390, height: 844)
    visit edit_organizer_about_path
    find("[data-organizer-menu-tab]").click

    assert_selector "[data-organizer-sidebar] [data-sidebar-line='profile']", visible: :visible
    look = menu_look
    assert_equal GLASS, look[:nav], look.inspect
    assert_equal "rgba(255, 255, 255, 0.07)", look[:on_bg], look.inspect
    assert_equal "none", look[:on_shadow], look.inspect
    assert_equal ["30px", "9999px", "rgba(255, 255, 255, 0.06)"], look[:plus], look.inspect
    assert_operator look[:count_gap], :<, 50, "the count sits by the +, at the right: #{look.inspect}"
  end

  test "the computer panel wears the same glass" do
    visit edit_organizer_about_path

    look = menu_look
    assert_equal GLASS, look[:nav], look.inspect
    assert_equal "rgba(255, 255, 255, 0.07)", look[:on_bg], look.inspect
    assert_equal "none", look[:on_shadow], look.inspect
  end

  private

  def menu_look
    page.evaluate_script(MENU_LOOK).symbolize_keys
  end
end
