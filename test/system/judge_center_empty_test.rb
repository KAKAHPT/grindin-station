# frozen_string_literal: true

require "application_system_test_case"

# The Judge Center's empty notes (owner, 2026-12-24; centred boxes before): "No calls", "No tables" and "No round is
# published yet" are plain words at the left, on the same edge as the title over them.
class JudgeCenterEmptyTest < ApplicationSystemTestCase
  LEFT = <<~JS
    ((selector) => {
      const range = document.createRange();
      range.selectNodeContents(document.querySelector(selector));
      return range.getBoundingClientRect().left;
    })(arguments[0])
  JS

  setup do
    @tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
    page.driver.browser.manage.window.resize_to(1440, 1000)
    sign_in_as(users(:organizer_user))
  end

  teardown { page.driver.browser.manage.window.resize_to(1280, 960) }

  test "before the first round: the notes start where their titles do" do
    visit organizer_tournament_judge_calls_path(@tournament)

    { "[data-judge-empty=waiting]" => "[data-judge-waiting] h2",
      "[data-judge-empty=in_progress]" => "[data-judge-in-progress] h2",
      "[data-judge-latest-none]" => "[data-judge-latest-notes] h2",
      "[data-judge-empty=no_round]" => "[data-judge-waiting] h2" }.each do |note, title|
      assert_in_delta page.evaluate_script(LEFT, title), page.evaluate_script(LEFT, note), 0.5, note
    end
    assert_text I18n.t("organizer.judge_calls.no_round")
  end
end
