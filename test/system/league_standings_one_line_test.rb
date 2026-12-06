# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-06: in the league standings a long name went onto a second line. Every name stays on one line (cut
# with an ellipsis), the table never scrolls sideways, and the rank column is just wide enough for three digits.
class LeagueStandingsOneLineTest < ApplicationSystemTestCase
  LONG = "Bartholomew Alexander Montgomery-Whitfield of the Northern Isles"
  FACTS = <<~JS
    (() => {
      const table = document.querySelector("[data-league-standings] table");
      const link = [...table.querySelectorAll("tbody td a")].find((a) => a.textContent.includes("Bartholomew"));
      const rows = [...table.querySelectorAll("tbody tr")].map((tr) => Math.round(tr.getBoundingClientRect().height));
      const rank = table.querySelector("thead th").getBoundingClientRect().width;
      const scroller = table.parentElement;
      return { lines: link.getClientRects().length, linkHeight: link.getBoundingClientRect().height, rows: rows,
               rank: rank, overflow: scroller.scrollWidth - scroller.clientWidth };
    })()
  JS

  setup do
    @league = LeagueBuilder.build(players: 5, organizer: users(:organizer_user).event_organizer)
    @league.event_participants.order(:created_at).first.player.user.update!(name: LONG)
  end

  test "on a phone a long name stays on one line and nothing scrolls sideways" do
    use_phone_viewport(width: 390, height: 844)
    visit league_path(@league, tab: "standings")
    assert_one_line_and_fits
  end

  test "on a small phone in Portuguese (longer headers) nothing scrolls sideways either" do
    use_phone_viewport(width: 360, height: 780)
    visit league_path(@league, tab: "standings", locale: "pt")
    assert_one_line_and_fits
  end

  test "on a computer a long name stays on one line and the rank column is narrow" do
    visit league_path(@league, tab: "standings")
    assert_one_line_and_fits
  end

  private

  def assert_one_line_and_fits
    assert_selector "[data-league-standings] tbody tr", count: 5
    facts = page.evaluate_script(FACTS)
    assert_equal 1, facts["lines"], "the long name is one line"
    assert_operator facts["linkHeight"], :<, 24, "the long name is one line high"
    assert_equal 1, facts["rows"].uniq.size, "every row has the same height: #{facts['rows']}"
    assert_operator facts["overflow"], :<=, 0, "the standings do not scroll sideways"
    assert_operator facts["rank"], :<=, 56, "the rank column fits three digits and no more"
  end
end
