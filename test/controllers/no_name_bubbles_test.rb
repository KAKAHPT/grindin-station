# frozen_string_literal: true

require "test_helper"

# Owner, 2026-12-23: the mouse over a player opened a bubble saying the name that is already there. No list has one;
# only a name the page cuts says itself whole.
class NoNameBubblesTest < ActionDispatch::IntegrationTest
  LONG = "Maximiliano Bartolomeu de Vasconcelos"

  setup do
    @user = users(:organizer_user)
    @user.update!(password: "password123")
    post session_path, params: { session: { email_address: @user.email_address, password: "password123" } }
  end

  def rename(participant, name)
    user = participant.player.user
    user ? user.update_columns(name: name) : participant.player.update_columns(guest_name: name) # rubocop:disable Rails/SkipsModelValidations
  end

  test "the organizer's roster and round page" do
    tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
    long, short = tournament.event_participants.order(:id).first(2)
    rename(long, LONG)
    rename(short, "Rui Paz")
    round = tournament.rounds.create!(type: SwissRound, number: 1, published: true, started_at: Time.current)
    CreatePodsJob.perform_now(round) if round.pods.none?

    get organizer_tournament_event_participants_path(tournament, layout: "application")
    assert_response :success
    assert_select "[data-roster-rows] [data-tooltip-target], [data-roster-rows] [role=tooltip]", 0
    assert_select "tr##{ActionView::RecordIdentifier.dom_id(long)} th[title=?]", LONG
    assert_select "tr##{ActionView::RecordIdentifier.dom_id(short)} th[title]", 0

    get polymorphic_path([:organizer, tournament, round.becomes(Round)])
    assert_response :success
    assert_select ".pod-rows li", minimum: 8
    assert_select "[data-tooltip-target^='tooltip-pods'], [id^='tooltip-pods']", 0
  end

  test "a league's standings and players, and the viewer's own picture" do
    league = LeagueBuilder.build(players: 6, organizer: event_organizers(:standard_organizer))
    long, short = league.event_participants.order(:id).first(2)
    rename(long, LONG)
    rename(short, "Rui Paz")

    get league_path(league, tab: "standings")
    assert_response :success
    assert_select "[data-league-row='#{long.id}'] a[title=?]", LONG
    assert_select "[data-league-row='#{short.id}'] a[title]", 0

    get organizer_league_path(league, tab: "players")
    assert_response :success
    assert_select "[data-roster-name][title=?]", LONG
    assert_select "[data-roster-name][data-name='Rui Paz'][title]", 0
    assert_select ".topbar-me-trigger:not([title]) .sr-only", text: @user.display_name
  end
end
