# frozen_string_literal: true

require "application_system_test_case"

# Organizer mode → About in the new look (owner's pick "B with lines", 2026-12-13): a glass card, dark glass fields,
# a hairline over each section, and View your page as a dark glass button with the globe.
class OrganizerAboutLookTest < ApplicationSystemTestCase
  setup { sign_in_as(users(:organizer_user)) }

  test "the About card, its fields, sections and View your page wear the glass" do
    use_phone_viewport(width: 390, height: 844)
    visit edit_organizer_about_path

    look = page.evaluate_script(<<~JS).symbolize_keys
      (() => {
        const s = (q) => getComputedStyle(document.querySelector(q));
        const section = s("[data-organizer-about] .form-section");
        return { card: s("[data-organizer-about]").backgroundColor,
                 field: s("[data-organizer-about] .field-input").backgroundColor,
                 field_text: s("[data-organizer-about] .field-input").color,
                 file: s("[data-organizer-about] .file-field").backgroundColor,
                 line: section.borderTopWidth + " " + section.borderTopColor,
                 view: s("a[data-about-view-page]").backgroundColor,
                 view_text: s("a[data-about-view-page]").color };
      })()
    JS
    assert_equal "rgba(30, 34, 39, 0.86)", look[:card], look.inspect
    assert_equal "rgba(255, 255, 255, 0.06)", look[:field], look.inspect
    assert_equal "rgb(255, 255, 255)", look[:field_text], look.inspect
    assert_equal "rgba(255, 255, 255, 0.06)", look[:file], look.inspect
    assert_equal "1px rgba(255, 255, 255, 0.1)", look[:line], look.inspect
    assert_equal "rgba(255, 255, 255, 0.06)", look[:view], look.inspect
    assert_equal "rgb(255, 255, 255)", look[:view_text], look.inspect
    assert_selector "a[data-about-view-page] svg"
  end
end
