# frozen_string_literal: true

require "application_system_test_case"

# League page: the pods and the standings look like a tournament's (owner, 2026-12-06; the pods had light grey rows
# since 2026-12-05): grey card, two light stripes, white writing, plain seat numbers, the player's picture or initial
# in the standings, rates as the tournament's (a decimal only when needed, never on 100).
# The player search sits above the standings card, at its right.
class LeaguePageLookTest < ApplicationSystemTestCase
  include SeenColour

  setup do
    @league = LeagueBuilder.build(players: 5, organizer: users(:organizer_user).event_organizer)
    @players = @league.event_participants.order(:created_at).to_a
    table = Leagues::Tables::Open.call(league: @league, participant: @players[0])
    @players[1..3].each { |participant| Leagues::Tables::Join.call(table: table, participant: participant) }
  end

  # Owner, 2026-12-09: the league standings as the organizer's desk shows them (see-through glass card, faint stripes:
  # odd a touch lighter, even darker, white writing).
  test "the standings rows have the organizer standings' colours" do
    visit league_path(@league, tab: "standings")
    assert_selector "[data-league-standings] tbody tr[data-league-row]", minimum: 2
    assert_includes 95..125, seen("[data-league-standings] tbody tr:nth-child(2 of [data-league-row]) td")
    assert_includes 130..160, seen("[data-league-standings] tbody tr:nth-child(1 of [data-league-row]) td")
    assert_operator ink("[data-league-standings] tbody tr:nth-child(2 of [data-league-row]) td a"), :>=, 650,
                    "the name is white"
    assert_operator ink("[data-league-standings] tbody tr:nth-child(2 of [data-league-row]) td"), :>=, 450,
                    "the rank is a light grey"
    # Semibold as the tournament standings' names and points (owner, 2026-12-11).
    assert_operator weight("[data-league-standings] tbody td a"), :>=, 600, "the names are semibold"
    assert_operator weight("[data-league-score]"), :>=, 600, "the score is semibold"
  end

  # Owner, 2026-12-09: the rows keep their colour under the pointer.
  test "the standings rows do not change colour under the pointer" do
    visit league_path(@league, tab: "standings")
    %w[1 2].each do |n|
      row = "[data-league-standings] tbody tr:nth-child(#{n} of [data-league-row]) td"
      before = seen(row)
      find("[data-league-standings] tbody tr:nth-child(#{n} of [data-league-row])").hover
      assert_equal before, seen(row), "row #{n} keeps its stripe"
    end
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

  test "the standings show each player's picture or initial, no title of their own and a full 100 without a decimal" do
    Results::Apply.call(pod: @league.league_tables.first.pod, type: "Win", winner: @players[0],
                        by: users(:organizer_user))
    visit league_path(@league, tab: "standings")
    assert_selector "[data-league-standings] tbody tr[data-league-row]", minimum: 2
    assert_selector "[data-league-standings] tbody tr [data-standings-initial], " \
                    "[data-league-standings] tbody tr [data-standings-avatar]", minimum: 2
    assert_no_selector "[data-league-standings] > .card-title"
    assert_selector "[data-league-row='#{@players[0].id}'] [data-league-win-rate]", text: /\A100%\z/
  end

  # Owner, 2026-12-06: as in a tournament's standings, a phone shows place, player, score and win rate; the rest
  # (games, opponents' win rate, W-L-D) opens under the row's "+", so the name has the room.
  test "on a phone the rest of a row opens under its plus" do
    use_phone_viewport
    visit league_path(@league, tab: "standings")
    row = "[data-league-row='#{@players[0].id}']"
    assert_no_selector "#{row} [data-league-games]", visible: :visible
    assert_no_selector "[data-league-standings] tr[data-standing-detail]", visible: :visible
    find("#{row} [data-standing-more]").click
    within("[data-league-standings] tr[data-standing-detail]:not([hidden])") do
      assert_text I18n.t("leagues.standings.games").upcase
      assert_text I18n.t("leagues.standings.opponents_win_rate").upcase
      assert_text I18n.t("standings.columns.wld").upcase
    end
    overflow = "(() => { const s = document.querySelector('[data-league-standings] .overflow-x-auto'); " \
               "return s.scrollWidth - s.clientWidth; })()"
    assert_operator page.evaluate_script(overflow), :<=, 0, "nothing scrolls sideways"
  end

  test "on a computer every column shows and there is no plus" do
    visit league_path(@league, tab: "standings")
    assert_selector "[data-league-row='#{@players[0].id}'] [data-league-games]"
    assert_no_selector "[data-league-standings] [data-standing-more]", visible: :visible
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
