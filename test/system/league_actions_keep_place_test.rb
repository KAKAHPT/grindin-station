# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-13: the league page came back at its top after the decklist's Save (and Leave, Sign up), and for
# everyone watching whenever someone opened or joined a table (a live refresh). It refreshes in place now.
class LeagueActionsKeepPlaceTest < ApplicationSystemTestCase
  include KeepPlace

  test "league: saving the decklist keeps the place and the tab" do
    league = LeagueBuilder.build(players: 5, organizer: users(:organizer_user).event_organizer)
    player = league.event_participants.order(:id).first.player.user
    player.update!(password: "password123")
    use_phone_viewport(width: 390, height: 600)
    sign_in_as(player)
    visit league_path(league.slug, tab: "about")

    scroll_to_and_mark("form[data-league-deck-form] button")
    find("[data-keep-mark]").click

    assert_current_path(/tab=about/)
    assert_kept_place
  end

  test "league: someone opening a table does not send the others to the top" do
    league = LeagueBuilder.build(players: 9, organizer: users(:organizer_user).event_organizer)
    parts = league.event_participants.order(:id).to_a
    3.times { |i| Leagues::Tables::Open.call(league: league, participant: parts[i]) }
    viewer = parts.last.player.user
    viewer.update!(password: "password123")
    use_phone_viewport(width: 390, height: 520)
    sign_in_as(viewer)
    visit league_path(league, tab: "tables")

    scroll_to_and_mark("article[data-league-table]")
    Leagues::Tables::Open.call(league: league, participant: parts[4])
    page.execute_script("Turbo.session.refresh(location.href)")
    sleep 1

    assert_kept_place
  end

  test "league: a live refresh leaves an open Player path and the page behind it where they were" do
    league = LeagueBuilder.build(players: 9, organizer: users(:organizer_user).event_organizer)
    parts = league.event_participants.order(:id).to_a
    use_phone_viewport(width: 390, height: 520)
    visit league_path(league, tab: "standings")
    as_iphone
    all("a[data-player-path]").last.click
    assert_selector "dialog[data-player-path-dialog][open]"
    y = -page.evaluate_script("parseInt(document.body.style.top, 10)")
    assert_operator y, :>, 40, "the page is not scrolled down"

    Leagues::Tables::Open.call(league: league, participant: parts.first)
    page.execute_script("Turbo.session.refresh(location.href)")
    sleep 1

    assert_selector "dialog[data-player-path-dialog][open]"
    assert_equal "fixed", page.evaluate_script("document.body.style.position"), "the page behind came loose"
    find("[data-path-close]").click
    assert_no_selector "dialog[data-player-path-dialog][open]"
    assert_in_delta y, page.evaluate_script("window.scrollY"), 3
  end
end
