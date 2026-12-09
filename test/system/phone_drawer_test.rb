# frozen_string_literal: true

require "application_system_test_case"

# Phones: the menu button sits left of the mark and opens the links in a drawer from the left; its close button and a
# tap on the darkened page close it again. Wider screens keep the links in the bar as text, without their icons.
class PhoneDrawerTest < ApplicationSystemTestCase
  test "the menu button opens the drawer from the left and the close button or the page closes it" do
    use_phone_viewport(width: 375, height: 812)
    visit events_path

    burger = find(".topbar-burger")
    assert_operator burger.rect.x, :<, find(".topbar-brand").rect.x, "the menu button comes before the mark"
    assert_no_selector ".topbar-links a", visible: :visible

    burger.click
    assert_selector ".topbar-links a", text: I18n.t("topbar.events"), visible: :visible
    assert_selector ".topbar-drawer-head .gsl-full", visible: :visible
    wait_for_drawer_at_rest
    assert_equal "true", burger["aria-expanded"]
    hidden = page.evaluate_script(<<~JS)
      [".topbar-burger", ".topbar-brand"].map((s) => getComputedStyle(document.querySelector(s)).visibility)
    JS
    assert_equal %w[hidden hidden], hidden, "the bar's mark and menu button do not show through the drawer"

    find(".topbar-close").click
    assert_no_selector ".topbar-links a", visible: :visible
    assert_equal "false", burger["aria-expanded"]

    burger.click
    assert_selector ".topbar-links a", visible: :visible
    page.execute_script("document.querySelector('.topbar-shade').click()")
    assert_no_selector ".topbar-links a", visible: :visible
    assert_current_path events_path, ignore_query: true
  end

  test "the drawer keeps its dark glass but lets the page show through a little" do
    use_phone_viewport(width: 375, height: 812)
    visit events_path
    find(".topbar-burger").click
    assert_selector ".topbar-links a", visible: :visible

    alphas = page.evaluate_script(<<~JS)
      [...getComputedStyle(document.getElementById("topbar-panel")).backgroundImage
        .matchAll(/rgba\\(\\s*(\\d+),\\s*(\\d+),\\s*(\\d+),\\s*([\\d.]+)\\)/g)]
        .map((m) => Number(m[4])).filter((a) => a > 0.5)
    JS
    assert_equal 2, alphas.size, "both dark stops of the glass are see-through"
    alphas.each { |a| assert_includes 0.7..0.9, a, "a little transparent, not much" }
    blur = page.evaluate_script("getComputedStyle(document.getElementById('topbar-panel')).backdropFilter")
    assert_equal "blur(14px)", blur, "the page behind the drawer is blurred, not sharp"
  end

  test "the viewer's picture is hidden while the drawer is open" do
    sign_in_as(users(:player_one))
    use_phone_viewport(width: 390, height: 844)
    visit events_path
    assert_selector ".topbar-me", visible: :visible
    find(".topbar-burger").click
    assert_selector ".topbar-links a", visible: :visible
    assert_selector ".topbar-me", visible: :hidden
    # A click while the drawer still slides can miss the close button on a slow machine (failed twice on CI).
    wait_for_drawer_at_rest
    find(".topbar-close").click
    assert_selector ".topbar-me", visible: :visible
  end

  test "on a computer the links stay in the bar without icons" do
    visit events_path
    assert_selector ".topbar-links a", text: I18n.t("topbar.events"), visible: :visible
    assert_no_selector ".topbar-links .topbar-link-icon", visible: :visible
    assert_no_selector ".topbar-burger", visible: :visible
  end

  private

  # The drawer slides in (0.22 s): wait until it rests at the left edge.
  def wait_for_drawer_at_rest
    page.document.synchronize do
      left = page.evaluate_script("document.getElementById('topbar-panel').getBoundingClientRect().left").round
      raise Capybara::ExpectationNotMet, "drawer at #{left}" unless left.zero?
    end
  end
end
