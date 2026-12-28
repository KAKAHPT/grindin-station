# frozen_string_literal: true

require "test_helper"

# The line above a league's name says its state and format, as a tournament's does (owner, 2026-12-12); it read
# "Grindin" while the league was in play.
class LeagueHeaderStateTest < ActionDispatch::IntegrationTest
  setup { @league = LeagueBuilder.build(players: 4, organizer: event_organizers(:standard_organizer)) }

  test "a league in play reads Playing" do
    get league_path(@league)

    assert_select ".evhead-state", text: "Playing"
  end

  test "a league open for registration reads its state" do
    @league.update_columns(state: "registration_open") # rubocop:disable Rails/SkipsModelValidations
    get league_path(@league)

    assert_select ".evhead-state", text: "Registration open"
  end

  # The league's own rule is on its page, not with the tournaments' (owner, 2026-12-28).
  test "a league of open tables says how seats are given, beside the wager" do
    get league_path(@league, locale: "pt")

    assert_select "[data-league-wager] + [data-league-seats] p", text: /uma vez em cada quatro jogos/
  end
end
