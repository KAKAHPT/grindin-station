# frozen_string_literal: true

require "application_system_test_case"

# The Judge Center's empty notes (owner, 2026-12-13): "No table is waiting for a judge", "No judge is at a table" and
# "No round is published yet" are small boxes centred in their place, like "Waiting for pairings", not boxes as wide
# as the column.
class JudgeCenterEmptyTest < ApplicationSystemTestCase
  BOX = <<~JS
    ((selector) => {
      const box = document.querySelector(selector);
      const r = box.getBoundingClientRect(), p = box.parentElement.getBoundingClientRect();
      return { width: r.width, left: r.left - p.left, right: p.right - r.right };
    })(arguments[0])
  JS

  setup do
    @tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
    page.driver.browser.manage.window.resize_to(1440, 1000)
    sign_in_as(users(:organizer_user))
  end

  teardown { page.driver.browser.manage.window.resize_to(1280, 960) }

  test "before the first round: the three notes are small and centred" do
    visit organizer_tournament_judge_calls_path(@tournament)

    %w[[data-judge-empty=waiting] [data-judge-empty=in_progress] [data-judge-empty=no_round]].each do |selector|
      box = page.evaluate_script(BOX, selector)
      assert box["width"] <= 420, "#{selector} #{box}"
      assert_in_delta box["left"], box["right"], 2, "#{selector} #{box}"
    end
    assert_text I18n.t("organizer.judge_calls.no_round")
  end
end
