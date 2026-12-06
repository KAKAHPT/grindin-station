# frozen_string_literal: true

require "application_system_test_case"

# League page: the pods and the standings look like a tournament's (owner, 2026-12-06; the pods had light grey rows
# since 2026-12-05): grey card, two light stripes, white writing, plain seat numbers, the player's picture or initial
# in the standings, rates with one decimal. The player search sits above the standings card, at its right.
class LeaguePageLookTest < ApplicationSystemTestCase
  include SeenColour

  setup do
    @league = LeagueBuilder.build(players: 5, organizer: users(:organizer_user).event_organizer)
    @players = @league.event_participants.order(:created_at).to_a
    table = Leagues::Tables::Open.call(league: @league, participant: @players[0])
    @players[1..3].each { |participant| Leagues::Tables::Join.call(table: table, participant: participant) }
  end

  # Owner, 2026-12-05: the league standings in the tournament standings' colours (grey card, two light stripes,
  # white writing).
  test "the standings rows have the tournament standings' colours" do
    visit league_path(@league, tab: "standings")
    assert_selector "[data-league-standings] tbody tr", minimum: 2
    assert_includes 215..300, seen("[data-league-standings] tbody tr:nth-child(2) td")
    assert_includes 245..330, seen("[data-league-standings] tbody tr:nth-child(1) td")
    assert_operator ink("[data-league-standings] tbody tr:nth-child(2) td a"), :>=, 650, "the name is white"
    assert_operator ink("[data-league-standings] tbody tr:nth-child(2) td"), :>=, 450, "the rank is a light grey"
    assert_operator weight("[data-league-standings] tbody td a"), :>=, 700, "the names are bold"
    assert_operator weight("[data-league-score]"), :>=, 700, "the score is bold"
  end

  test "the player search sits above the standings card, at its right" do
    visit league_path(@league, tab: "standings")
    band = box("[data-league-standings]")
    search = box("[data-standings-search] label")
    assert_operator search[1], :<=, band[0], "above the card"
    assert_operator band[0] - search[1], :<=, 40, "right above it"
    assert_in_delta band[2], search[2], 24, "at the right edge"
  end

  test "the pod rows have the tournament pods' colours and plain seat numbers" do
    visit league_path(@league, tab: "tables")
    assert_selector ".game-card ol > li", minimum: 2
    assert_includes 245..330, seen(".game-card ol > li:nth-child(1)")
    assert_includes 215..300, seen(".game-card ol > li:nth-child(2)")
    assert_operator ink(".game-card ol > li:nth-child(2) span.truncate"), :>=, 600, "the name is light"
    seat = "getComputedStyle(document.querySelector('.game-card ol > li > span:first-child')).backgroundColor"
    assert_equal "rgba(0, 0, 0, 0)", page.evaluate_script(seat), "the seat number has no square"
  end

  test "the standings show each player's picture or initial, no title of their own and rates with one decimal" do
    Results::Apply.call(pod: @league.league_tables.first.pod, type: "Win", winner: @players[0],
                        by: users(:organizer_user))
    visit league_path(@league, tab: "standings")
    assert_selector "[data-league-standings] tbody tr", minimum: 2
    assert_selector "[data-league-standings] tbody tr [data-standings-initial], " \
                    "[data-league-standings] tbody tr [data-standings-avatar]", minimum: 2
    assert_no_selector "[data-league-standings] > .card-title"
    assert_selector "[data-league-row='#{@players[0].id}'] [data-league-win-rate]", text: "100.0%"
  end

  private

  # An element's top, bottom and right edge on the page.
  def box(selector)
    rect = "document.querySelector(#{selector.to_json}).getBoundingClientRect()"
    page.evaluate_script("(() => { const r = #{rect}; return [r.top, r.bottom, r.right]; })()")
  end

  def weight(selector)
    page.evaluate_script("getComputedStyle(document.querySelector(#{selector.to_json})).fontWeight").to_i
  end

  # The writing's colour, its red, green and blue added up (white is 765).
  def ink(selector)
    page.evaluate_script("getComputedStyle(document.querySelector(#{selector.to_json})).color.match(/\\d+/g)" \
                         ".slice(0, 3).map(Number).reduce((a, b) => a + b)")
  end
end
