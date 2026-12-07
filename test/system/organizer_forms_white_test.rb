# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-07: on the new tournament, league and circuit forms every text is white, the checkbox labels and the
# Back / Cancel link beside the submit button too (labels and help lines: phone_review_white_texts_test).
class OrganizerFormsWhiteTest < ApplicationSystemTestCase
  WHITE = "rgb(255, 255, 255)"

  test "new tournament, league and circuit forms: checkbox labels and the back link are white" do
    sign_in_as users(:organizer_user)
    use_phone_viewport

    [new_organizer_tournament_path, new_organizer_league_path, new_organizer_circuit_path].each do |path|
      visit path
      assert_selector "form input[type=checkbox]"
      colours = page.evaluate_script(<<~JS)
        [...document.querySelectorAll("form input[type=checkbox][id]")].map(box => document.querySelector(`label[for="${box.id}"]`)).filter(Boolean)
          .concat([...document.querySelectorAll("main form a.btn-ghost, [data-form-footer] a.btn-ghost")])
          .map(el => getComputedStyle(el).color)
      JS
      assert_equal [WHITE], colours.uniq, path
    end
  end
end
