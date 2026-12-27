# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-15 (option B on the other pages): on a computer (1280 px and up) My events, Circuits, Organizers,
# Rankings and Metagame lose their banner and hold their filter bar under the top bar, in glass while held;
# Organizers' country and Metagame's country and size go into the Filters drawer. Phones and tablets stay as they were.
class ListPagesComputerBarTest < ApplicationSystemTestCase
  PAGES = {
    "circuits" => -> { circuits_path },
    "organizers" => -> { organizers_path },
    "rankings" => -> { rankings_path },
    "metagame" => -> { metagame_path }
  }.freeze
  WITH_BANNER = PAGES.except("rankings").freeze # /rankings opens with its title everywhere (owner, 2026-12-27)

  SCROLL_PAST_BAR = "document.body.style.paddingBottom = '2000px'; var b = document.querySelector('.desk-bar'); " \
                    "window.scrollTo(0, b.getBoundingClientRect().top + window.scrollY - 56 + 30)"

  def wait_until(seconds = 2)
    deadline = Time.current + seconds
    loop do
      return true if yield
      return false if Time.current > deadline

      sleep 0.05
    end
  end

  def banner_height
    page.evaluate_script("(function () { var b = document.querySelector('[data-list-header]'); " \
                         "return b ? b.getBoundingClientRect().height : -1; })()")
  end

  def bar = find(".desk-bar")

  PAGES.each do |name, path|
    test "computer: #{name} has no banner and holds its bar under the top bar" do
      visit instance_exec(&path)

      assert_operator banner_height, :<=, 1
      assert_equal "sticky", bar.evaluate_script("getComputedStyle(this).position")
      page.execute_script(SCROLL_PAST_BAR)
      assert_selector ".desk-bar[data-stuck]"
      assert_in_delta 56, bar.evaluate_script("this.getBoundingClientRect().top"), 1
      assert(wait_until { bar.evaluate_script("getComputedStyle(this, '::before').opacity") == "1" }, "the glass shows")
    end
  end

  WITH_BANNER.each do |name, path|
    # The bar has been held on phones too since 2026-12-23 (PhoneBarsHeldTest).
    test "phone: #{name} keeps its banner" do
      use_phone_viewport
      visit instance_exec(&path)

      assert_operator banner_height, :>, 40
      assert_equal 390, page.evaluate_script("document.documentElement.scrollWidth")
    end
  end

  test "computer: My events has no banner and holds its search bar" do
    sign_in_as(users(:player_one))
    visit my_events_path

    assert_operator banner_height, :<=, 1
    assert_equal "sticky", find(".me-head.desk-bar").evaluate_script("getComputedStyle(this).position")
  end

  test "phone: My events keeps its banner" do
    use_phone_viewport
    sign_in_as(users(:player_one))
    visit my_events_path

    assert_operator banner_height, :>, 40
    assert_equal "static", find(".me-head").evaluate_script("getComputedStyle(this).position")
  end

  test "computer: Organizers' country is in the Filters drawer, and still filters" do
    visit organizers_path

    assert_no_selector "[data-organizer-filters] select[name=country]"
    find(".fold-desk-btn").click
    assert_selector ".fold-desk-panel[data-open] select[name=country]"
    panel_height = find(".fold-desk-panel").evaluate_script("this.getBoundingClientRect().height")
    assert_in_delta page.evaluate_script("window.innerHeight"), panel_height, 2
    find("[data-filter-fold-close]").click
    assert_no_selector ".fold-desk-panel[data-open]"
  end

  test "computer: Metagame's country and size are in the drawer" do
    visit metagame_path

    assert_no_selector ".sm-tools select[name=size]"
    find(".fold-desk-btn").click
    assert_selector ".fold-desk-panel[data-open] select[name=size]"
    assert_selector ".fold-desk-panel[data-open] select[name=country]"
  end

  test "phone: Organizers' and Metagame's selects stay on the bar, with no Filters button" do
    use_phone_viewport
    [organizers_path, metagame_path].each do |path|
      visit path

      assert_selector "form[data-filter-bar] select[name=country]"
      assert_no_selector ".fold-desk-btn"
    end
  end

  test "tablet: none of the computer's pieces" do
    page.current_window.resize_to(1024, 900)
    WITH_BANNER.each_value do |path|
      visit instance_exec(&path)

      assert_operator banner_height, :>, 40
      assert_equal "static", bar.evaluate_script("getComputedStyle(this).position")
      assert_no_selector ".fold-desk-btn", visible: :visible
    end
  ensure
    page.current_window.resize_to(1280, 960)
  end
end
