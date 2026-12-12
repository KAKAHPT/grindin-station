# frozen_string_literal: true

require "test_helper"

# The line above a league's name says its state and format, as a tournament's does (owner, 2026-12-12); it read
# "Grindin" while the league was in play.
class LeagueHeaderEyebrowTest < ActionDispatch::IntegrationTest
  setup { @league = LeagueBuilder.build(players: 4, organizer: event_organizers(:standard_organizer)) }

  test "a league in play reads Playing and its format" do
    get league_path(@league)

    assert_select ".evhead-eyebrow", text: "Playing · Commander / cEDH"
  end

  test "a league open for registration reads its state and format" do
    @league.update_columns(state: "registration_open") # rubocop:disable Rails/SkipsModelValidations
    get league_path(@league)

    assert_select ".evhead-eyebrow", text: "Registration open · Commander / cEDH"
  end
end
