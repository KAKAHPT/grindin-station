# frozen_string_literal: true

require "application_system_test_case"

# The game loss bar must be seen, not only be in the page (owner, 2026-12-13): the player's row shows a soft red
# ground with a red bar at its left in the public pairings, My table, the Judge Center and the organizer's round page.
# The pods' own row rules (stripes, the px-card reset) must never paint over it.
class PenaltyBarLookTest < ApplicationSystemTestCase
  RED_GROUND = "rgba(220, 38, 38, 0.16)"

  setup do
    @tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
    @round = @tournament.rounds.create!(type: SwissRound, number: 1)
    @round.update!(published: true, started_at: 10.minutes.ago)
    pod = @round.pods.order(:number).first
    @player = pod.seatings.order(:order).first.event_participant
    Infraction.create!(player_id: @player.player_id, event: @tournament, pod: pod, kind: "game_play_errors",
                       category: "game_rule_violation", penalty: "game_loss", description: "Drew extra cards")
  end

  test "the public pairings show the red bar" do
    visit play_pairings_path(@tournament.slug)
    assert_red_bar
  end

  test "My table shows the red bar" do
    user = @player.player.user
    user.update!(password: "password123")
    sign_in_as(user)
    visit play_me_path(@tournament.slug)
    assert_red_bar
  end

  test "the Judge Center and the round page show the red bar" do
    sign_in_as(users(:organizer_user))
    visit organizer_tournament_judge_calls_path(@tournament)
    assert_red_bar
    visit organizer_tournament_round_path(@tournament, @round)
    assert_red_bar
  end

  private

  def assert_red_bar
    assert_selector "li[data-penalty=game_loss] [data-penalty-word]", text: /game loss/i
    row = "getComputedStyle(document.querySelector('li[data-penalty=game_loss]'))"
    assert_equal RED_GROUND, page.evaluate_script("#{row}.backgroundColor"), "the row has no red ground"
    assert_match(/rgb\(239, 68, 68\) 4px 0px 0px 0px inset/, page.evaluate_script("#{row}.boxShadow"),
                 "the row has no red bar at its left")
  end
end
