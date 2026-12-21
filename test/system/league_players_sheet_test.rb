# frozen_string_literal: true

require "application_system_test_case"

# Owner on a phone, 2026-12-21: on the league's Players tab a long name pushed Remove onto the next line. Now each
# row is the name on one line (an ellipsis) with a ⋯ at the right, always beside it; the ⋯ opens the player's sheet,
# where the organizer suspends them for a few days with a reason.
class LeaguePlayersSheetTest < ApplicationSystemTestCase
  ROWS = <<~JS
    [...document.querySelectorAll("[data-roster-player]")].map((row) => {
      const name = row.querySelector("[data-roster-name]").getBoundingClientRect();
      const more = row.querySelector("[data-roster-more]").getBoundingClientRect();
      return { sameLine: Math.abs((name.top + name.bottom) / 2 - (more.top + more.bottom) / 2) < 14,
               inside: more.right <= window.innerWidth, nameRight: name.right, moreLeft: more.left };
    })
  JS

  setup do
    @organizer = users(:organizer_user)
    @league = LeagueBuilder.build(players: 4, organizer: @organizer.event_organizer)
    @long = @league.event_participants.order(:created_at).first
    @long.player.user.update!(name: "Maximiliano Bartolomeu de Albuquerque e Vasconcelos Rodrigues")
  end

  def row_fits!
    rows = page.evaluate_script(ROWS)
    rows.each do |row|
      assert row["sameLine"], "the ⋯ left its row: #{row}"
      assert row["inside"], "the ⋯ is off the screen: #{row}"
      assert_operator row["nameRight"], :<=, row["moreLeft"], "the name runs under the ⋯: #{row}"
    end
    assert_equal false, page.evaluate_script("document.documentElement.scrollWidth > window.innerWidth")
  end

  [[390, 844], [360, 740]].each do |width, height|
    test "phone #{width}: a long name keeps the ⋯ beside it, and the sheet suspends for 3 days" do
      page.driver.browser.manage.window.resize_to(width, height)
      sign_in_as(@organizer)
      visit organizer_league_path(@league, tab: "players")

      assert_selector "[data-roster-player]", count: 4
      assert_selector "[data-roster-name]", text: "Maximiliano Bartolomeu"
      row_fits!

      find("[data-roster-player='#{@long.id}'] [data-roster-more]").click
      within("[data-player-sheet]") do
        assert_selector "[data-sheet-figure]", count: 4
        find("label", text: I18n.t("league_desk.sheet.days", count: 3)).click
        fill_in "reason", with: "Left a table without a word"
        click_on I18n.t("league_desk.sheet.suspend")
      end

      assert_selector "[data-roster-player='#{@long.id}'] [data-roster-line]", text: /Suspended until/
      assert_in_delta 3.days.from_now, @long.reload.suspended_until, 60
      row_fits!
    end
  end

  test "computer: the rows and the chips" do
    sign_in_as(@organizer)
    visit organizer_league_path(@league, tab: "players")

    assert_selector "[data-roster-chip]", count: 3
    row_fits!
  end
end
