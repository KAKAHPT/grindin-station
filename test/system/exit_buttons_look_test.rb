# frozen_string_literal: true

require "application_system_test_case"

# Owner on staging, 2026-12-12 (option C of four): the buttons that take a player out of an event (Drop on the You
# card and in its dialog, Leave the league, Drop and Leave on /my-events) were out of the new look (a bordeaux block,
# a soft orange one). They are one look now: a dark glass button with white letters and a small red dot before the word.
# Owner on a phone, 2026-12-21: no red dot any more, only the word.
class ExitButtonsLookTest < ApplicationSystemTestCase
  GLASS = "rgba(255, 255, 255, 0.06)"
  EDGE = "rgba(255, 255, 255, 0.16)"
  WHITE = "rgb(255, 255, 255)"

  setup do
    @user = users(:player_one)
  end

  test "Drop on the You card and in its dialog" do
    tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                         state: :registration_open)
    tournament.event_participants.first.update!(player: @user.player)
    use_phone_viewport
    sign_in_as(@user)
    visit play_event_path(tournament.slug)

    assert_exit_look "[data-drop-open]"
    assert_exit_look "[data-you] [data-add-to-calendar]" # beside it, the same quiet look (owner, 2026-12-24)
    find("[data-drop-open]").click
    assert_selector "[data-drop-dialog][open]"
    assert_exit_look "[data-drop-confirm]"
  end

  test "Leave the league on the league page" do
    league = LeagueBuilder.build(players: 4, organizer: users(:organizer_user).event_organizer)
    league.event_participants.first.update!(player: @user.player)
    sign_in_as(@user)
    visit league_path(league, tab: "about")

    assert_exit_look "button[data-league-leave]"
  end

  test "Drop and Leave on /my-events" do
    tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer), state: :swiss)
    tournament.event_participants.first.update!(player: @user.player)
    league = LeagueBuilder.build(players: 4, organizer: users(:organizer_user).event_organizer)
    league.event_participants.first.update!(player: @user.player)
    sign_in_as(@user)
    visit my_events_path

    assert_exit_look "[data-my-live='#{tournament.slug}'] button[data-my-drop]"
    assert_exit_look "button[data-my-leave]"
  end

  private

  def assert_exit_look(css)
    assert_selector css
    look = page.evaluate_script(<<~JS, css)
      (() => {
        const el = [...document.querySelectorAll(arguments[0])].find((e) => e.offsetParent);
        const s = getComputedStyle(el), dot = getComputedStyle(el, "::before");
        return [s.backgroundColor, s.borderTopColor, s.color, dot.content];
      })()
    JS
    assert_equal [GLASS, EDGE, WHITE, "none"], look, "#{css} is not the dark glass without a dot: #{look.inspect}"
  end
end
