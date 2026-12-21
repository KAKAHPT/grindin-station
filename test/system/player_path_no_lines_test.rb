# frozen_string_literal: true

require "application_system_test_case"

# Owner on a phone, 2026-12-21: the Player path dialog loses its lines as My round's Road so far did: none under the
# title, none around or between place, score, W-L-D and win rate, no edge on the games' box and none between the
# games. The dialog keeps its own frame and the games their ground.
class PlayerPathNoLinesTest < ApplicationSystemTestCase
  LOOK = <<~JS
    (() => { const d = document.querySelector("dialog[data-player-path-dialog][open]"), s = (el) => getComputedStyle(el);
             const stats = d.querySelector(".path-stats"), games = d.querySelector("[data-path-games] ol");
             return { lines: [s(d.querySelector(":scope > * > div, :scope > div")).borderBottomWidth,
                              s(stats).borderTopWidth, s(stats).borderBottomWidth,
                              ...[...stats.children].map((cell) => s(cell).borderLeftWidth),
                              ...[...d.querySelectorAll(".path-step + .path-step")].map((row) => s(row).borderTopWidth)],
                      edge: s(games).boxShadow, ground: s(games).backgroundColor,
                      between: d.querySelectorAll(".path-step + .path-step").length }; })()
  JS

  setup do
    @league = LeagueBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
    @league.update!(result_confirmation: "none")
    players = @league.event_participants.order(:created_at).to_a
    2.times do
      pod = LeagueBuilder.fill_table!(@league, players)
      Results::Report.call(pod: pod, participant: players.first, type: "Win", winner: players.first)
    end
  end

  [[390, 844], [1280, 900]].each do |width, height|
    test "the Player path has no lines at #{width}" do
      page.driver.browser.manage.window.resize_to(width, height)
      visit league_path(@league, tab: "standings")
      find("a[data-player-path]", match: :first).click
      assert_selector "dialog[data-player-path-dialog][open] .path-step", count: 2
      look = page.evaluate_script(LOOK)
      assert_equal ["0px"], look["lines"].uniq
      assert_equal "none", look["edge"]
      assert_equal 1, look["between"]
      assert_not_includes ["rgba(0, 0, 0, 0)", "transparent"], look["ground"]
    end
  end
end
