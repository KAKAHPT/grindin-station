# frozen_string_literal: true

require "application_system_test_case"

# Organizer mode wears one dark glass on every page (owner, 2026-12-23): the Create menu of the lists, the league's
# Feed and Tables, the Judge Center, Settings and My Subscription still had the old greys.
class OrganizerOneGlassTest < ApplicationSystemTestCase
  GLASS = "rgba(30, 34, 39, 0.86)"
  BUTTON = "rgba(255, 255, 255, 0.06)"

  setup do
    @organizer = event_organizers(:standard_organizer)
    @event = TournamentBuilder.build(players: 4, organizer: @organizer, state: :swiss)
    @event.rounds.create!(type: SwissRound, number: 1).update!(published: true, started_at: 5.minutes.ago)
    sign_in_as users(:organizer_user)
  end

  # On a phone the tournaments' Create stood on a second line and its menu opened past the left edge.
  test "Create opens the dashboard's menu on every list, inside the screen" do
    [[1440, 900], [390, 844], [360, 740]].each do |width, height|
      use_phone_viewport(width: width, height: height)
      [organizer_tournaments_path, organizer_leagues_path, organizer_circuits_path].each do |list|
        visit list
        find("[data-create-menu] summary").click
        assert_selector "[data-create-menu] .hero-menu-item", count: 3
        left, right = page.evaluate_script(<<~JS)
          (() => { const r = document.querySelector("[data-create-menu] .hero-menu-panel").getBoundingClientRect(); return [r.left, r.right] })()
        JS
        assert_operator left, :>=, 0, "#{list} at #{width}: past the left edge"
        assert_operator right, :<=, width, "#{list} at #{width}: past the right edge"
      end
    end
  end

  # The page's box clipped the menu, so on a phone an empty list, a short page, hid its last choices.
  test "on a phone's empty list every choice of Create can be tapped" do
    League.where(event_organizer: @organizer).update_all(state: "canceled") # rubocop:disable Rails/SkipsModelValidations
    @organizer.circuits.destroy_all
    use_phone_viewport(width: 390, height: 844)
    [organizer_leagues_path, organizer_circuits_path, organizer_tournaments_path(filter: "past")].each do |list|
      visit list
      find("[data-create-menu] summary").click
      hidden = page.evaluate_script(<<~JS)
        [...document.querySelectorAll("[data-create-menu] .hero-menu-item")].filter((item) => {
          const r = item.getBoundingClientRect();
          return !item.contains(document.elementFromPoint((r.left + r.right) / 2, (r.top + r.bottom) / 2));
        }).map((item) => item.textContent.trim())
      JS
      assert_empty hidden, list
      assert_equal 390, page.evaluate_script("document.documentElement.scrollWidth"), list
    end
  end

  test "Settings and My Subscription have the glass card" do
    visit organizer_settings_path
    assert_equal GLASS, style("[data-organizer-settings]")
    visit organizer_subscription_path
    assert_equal GLASS, style("[data-subscription-plans]")
  end

  # Seen on 2026-12-23: Cancel was white on almost white in the pop-ups over a tournament's or a league's desk.
  test "the Judge Center's buttons are glass, Cancel in Give penalty too" do
    visit organizer_tournament_judge_calls_path(@event)
    assert_equal BUTTON, style("[data-message-open=players]")
    assert_equal "rgba(0, 0, 0, 0)", style("[data-judge-table-head]")
    seat = first("[data-seat-menu]")
    seat.find("summary").click
    seat.find("[data-judge-penalty]").click
    assert_selector "[data-modal-card] a.btn-ghost", text: I18n.t("common.cancel")
    assert_equal BUTTON, style("[data-modal-card] a.btn-ghost")
    assert_equal "rgb(255, 255, 255)", style("[data-modal-card] a.btn-ghost", "color")
  end

  test "the league's Feed and Tables are lists on the page, with no box around them" do
    league = LeagueBuilder.build(players: 8, organizer: @organizer)
    players = league.event_participants.order(:created_at).to_a
    played = LeagueBuilder.fill_table!(league, players[0..3])
    Results::Apply.call(pod: played, type: "Win", winner: players[0])
    LeagueBuilder.fill_table!(league, players[4..7])

    visit organizer_league_path(league, tab: "feed")
    assert_selector "[data-feed-game]"
    assert_equal "rgba(0, 0, 0, 0)", style("[data-desk-feed]")
    visit organizer_league_path(league, tab: "tables")
    assert_equal "rgba(0, 0, 0, 0)", style("[data-pending-tables]")
    assert_equal "rgba(30, 34, 39, 0.82)", style("[data-pending-table]")
    assert_equal BUTTON, style("[data-pending-table] .ox-won")
  end

  private

  def style(selector, property = "backgroundColor")
    page.evaluate_script("getComputedStyle(document.querySelector(#{selector.to_json})).#{property}")
  end
end
