# frozen_string_literal: true

require "test_helper"

# Share table (owner, 2026-12-11): on My table a share button whose QR opens, in a tournament, the pairings page at
# that table (players and result), and in a league the Tables tab at that table (with Join while it waits).
class TableShareTest < ActionDispatch::IntegrationTest
  test "a tournament table shares the pairings page at that table" do
    tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
    round = tournament.rounds.create!(type: SwissRound, number: 1)
    round.update!(published: true, started_at: Time.current)
    pod = round.pods.order(:number).first
    me = pod.event_participants.first
    user = me.player.user
    user.update!(password: "password123")
    post session_path, params: { session: { email_address: user.email_address, password: "password123" } }

    get play_me_path(tournament.slug)
    target = play_pairings_path(tournament.slug, round: 1, anchor: ActionView::RecordIdentifier.dom_id(pod))
    assert_equal target, css_select("[data-table-share] [data-share-button]").sole["data-share-url-value"]

    get play_pairings_path(tournament.slug, round: 1)
    assert_select "article##{ActionView::RecordIdentifier.dom_id(pod)}[data-pairing-table]", 1
  end

  test "a league table shares the Tables tab at that table, waiting or full" do
    league = LeagueBuilder.build(players: 5, organizer: event_organizers(:standard_organizer))
    players = league.event_participants.order(:created_at).to_a
    user = User.create!(name: players[0].name, email_address: "mesa-#{SecureRandom.hex(4)}@example.com",
                        password: "password123", confirmed_at: Time.current)
    players[0].update!(player: user.player)
    table = Leagues::Tables::Open.call(league: league, participant: players[0])
    post session_path, params: { session: { email_address: user.email_address, password: "password123" } }

    get league_path(league, tab: "mine")
    url = URI(css_select("[data-table-share] [data-share-button]").sole["data-share-url-value"])
    assert_equal [league_path(league.slug), "tab=tables", ActionView::RecordIdentifier.dom_id(table)],
                 [url.path, url.query, url.fragment]

    get league_path(league, tab: "tables")
    assert_select "article##{ActionView::RecordIdentifier.dom_id(table)}[data-waiting-table]", 1
  end
end
