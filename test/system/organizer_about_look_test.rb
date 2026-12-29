# frozen_string_literal: true

require "application_system_test_case"

# Organizer profile: the account's look, with no box of its own. Its three pages are lines of the menu at the left; on
# phones they are the button that says the page's name.
class OrganizerAboutLookTest < ApplicationSystemTestCase
  setup { sign_in_as(users(:organizer_user)) }

  test "the fields are dark glass with white letters, straight on the page" do
    visit edit_organizer_about_path

    look = page.evaluate_script(<<~JS)
      (() => {
        const of = (name) => getComputedStyle(document.querySelector(name))
        return { boxes: ["[data-organizer-profile]", ".ac-page", ".ac-form"].map((name) => of(name).backgroundColor),
                 field: [of(".ac-form .field-input").backgroundColor, of(".ac-form .field-input").color],
                 view: [of("a[data-about-view-page]").backgroundColor, of("a[data-about-view-page]").color] }
      })()
    JS
    assert_equal ["rgba(0, 0, 0, 0)"], look["boxes"].uniq
    assert_equal ["rgba(255, 255, 255, 0.06)", "rgb(255, 255, 255)"], look["field"]
    assert_equal ["rgba(0, 0, 0, 0)", "rgb(255, 255, 255)"], look["view"]
  end

  test "on a computer the menu's three lines open the pages" do
    visit edit_organizer_about_path
    assert_no_selector "[data-tabs-drawer-open]"

    within("[data-sidebar-sections]") { click_on "Links" }
    assert_selector "[data-organizer-profile=links] h2", text: "Links"
    assert_field "Website"
  end

  test "between a phone and a computer, with the menu put away, the page shows its three pages" do
    use_phone_viewport(width: 700, height: 390)
    visit edit_organizer_about_path
    within("[data-organizer-profile] nav") do
      assert_selector "a[aria-current=page]", text: "Profile"
      click_on "Visibility"
    end
    assert_selector "[data-organizer-profile=visibility]"

    page.driver.browser.manage.window.resize_to(1280, 960)
    use_phone_viewport(width: 1280, height: 900)
    assert_no_selector "[data-organizer-profile] nav" # the menu beside it has them
  end

  test "on a phone the button opens the pages, says where one is, and nothing passes the screen's edge" do
    sections = %w[profile links visibility]
    [[360, "pt"], [390, "es"]].each do |width, locale|
      use_phone_viewport(width: width, height: 800)
      sections.each do |section|
        visit edit_organizer_about_path(section: section, locale: locale)
        assert_no_selector "[data-organizer-profile] h2" # the button says it
        right = page.evaluate_script(<<~JS)
          Math.max(...[...document.querySelectorAll("[data-organizer-profile] *")].map((node) => node.getBoundingClientRect().right))
        JS
        assert_operator right, :<=, width, "#{section}, #{width} px"
      end
    end

    find("[data-tabs-drawer-open]").click
    within(".tabs-drawer-links") { find("a", text: "Enlaces").click }
    assert_selector "[data-tabs-drawer-here]", text: "Enlaces"
  end

  test "a refused save keeps the page, says why over the button and keeps what was typed" do
    visit edit_organizer_about_path(section: "links")
    fill_in "Instagram", with: "cedh.portugal"
    click_on "Save links"

    assert_selector "[data-organizer-profile=links] [role=alert]", text: "Instagram must be a full address"
    assert_field "Instagram", with: "cedh.portugal"
  end
end
