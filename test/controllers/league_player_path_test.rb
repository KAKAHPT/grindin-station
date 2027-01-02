# frozen_string_literal: true

require "test_helper"

# A player's path in a league (2026-12-05): a name in the league standings opens a dialog with their games,
# like the path at the end of a tournament.
class LeaguePlayerPathTest < ActionDispatch::IntegrationTest
  setup do
    @league = LeagueBuilder.build(players: 5, organizer: event_organizers(:standard_organizer))
    @league.update!(result_confirmation: "none")
    @players = @league.event_participants.order(:created_at).to_a
    @winner = @players[0]
    user = User.create!(name: @winner.name, email_address: "path-#{SecureRandom.hex(4)}@example.com",
                        password: "password123", confirmed_at: Time.current)
    @winner.update!(player: user.player)
    table = LeagueBuilder.fill_table!(@league, @players.first(4)) && @league.league_tables.sole
    post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
    post report_league_table_path(@league, table), params: { result: "win" }
    delete session_path
  end

  test "a name in the standings opens the player's path in a dialog" do
    get league_path(@league, tab: "standings")

    assert_select "[data-league-row='#{@winner.id}'] a[data-player-path][data-turbo-frame=player_path][href=?]",
                  league_standing_player_path(@league, @winner)
    assert_select "dialog[data-player-path-dialog] turbo-frame#player_path"
  end

  test "the path shows the place, the record and each game with who sat there and who won" do
    get league_standing_player_path(@league, @players[1])

    assert_response :success
    assert_select "turbo-frame#player_path [data-player-path='#{@players[1].id}']"
    assert_select "[data-path-stats]", text: /0-1-0/
    assert_select "[data-path-round]", 1
    assert_select "[data-path-round] b", text: "Game 1"
    assert_select "[data-path-result=loss]"
    assert_select "[data-path-where]", text: /\ASeat \d\z/
    assert_select "[data-path-seat] a[href=?]", league_standing_player_path(@league, @winner), text: @winner.name
    assert_select "[data-path-seat]:has(a[href='#{league_standing_player_path(@league, @winner)}']) .path-won", 1
  end

  test "someone who has not played yet has an empty path; another league's player is not found" do
    get league_standing_player_path(@league, @players[4])
    assert_select "[data-path-round]", 0

    other = LeagueBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
    get league_standing_player_path(@league, other.event_participants.first)
    assert_response :not_found
  end

  test "the latest game comes first; My round shows ten, the rest behind Show all, the dialog every game" do
    11.times do
      pod = LeagueBuilder.fill_table!(@league, @players.first(4))
      Results::Report.call(pod: pod, participant: @winner, type: "Win", winner: @winner)
    end

    get league_standing_player_path(@league, @winner)
    assert_equal (1..12).map { |number| "Game #{number}" }.reverse, css_select(".path-what b").map(&:text)
    assert_select "[data-path-all]", 0

    post session_path,
         params: { session: { email_address: @winner.player.user.email_address, password: "password123" } }
    get league_path(@league, tab: "mine")
    assert_select "[data-my-games] [data-path-games] > ol > [data-path-round]", 10
    assert_select "[data-my-games] [data-path-all] summary", text: "Show all 12"
    assert_select "[data-my-games] [data-path-all] [data-path-round]", 2
  end
end
