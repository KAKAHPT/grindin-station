# frozen_string_literal: true

require "application_system_test_case"

# A drawn table stands out from the won ones: a lighter card, a lighter band with the table's number, Draw larger.
class DrawnTableLookTest < ApplicationSystemTestCase
  include SeenColour

  WON = "[data-pod-number='1']"
  DRAWN = "[data-pod-number='2']"

  setup do
    @tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
    @round = @tournament.rounds.create!(type: SwissRound, number: 1)
    @round.update!(published: true, started_at: 10.minutes.ago)
    TournamentBuilder.play_round!(@tournament, winners: { 1 => 0, 2 => :draw })
  end

  test "the drawn table is lighter than the won one, on a computer and a phone" do
    assert_lighter
    use_phone_viewport
    assert_lighter
  end

  test "a penalty's red row and the player's own table still show on it" do
    seat = @round.pods.find_by!(number: 2).seatings.order(:order).first
    Infraction.create!(player_id: seat.event_participant.player_id, event: @tournament, pod: seat.pod,
                       kind: "game_play_errors", category: "game_rule_violation", penalty: "game_loss",
                       description: "Drew extra cards")
    user = seat.event_participant.player.user
    user.update!(password: "password123")
    sign_in_as(user)
    visit play_pairings_path(@tournament.slug)

    assert_selector "#{DRAWN}.px-draw.px-me li.px-pen"
    assert_equal "rgba(220, 38, 38, 0.16)", style_of("#{DRAWN} li.px-pen", "backgroundColor")
    assert_includes style_of(DRAWN, "boxShadow"), "0.42"
    visit play_me_path(@tournament.slug)
    assert_selector "[data-report-status]", text: "Draw"
    assert_operator seen("#my_table .mt-head"), :>, seen("#my_table .mt-num") + 40
  end

  private

  def assert_lighter
    visit play_pairings_path(@tournament.slug)
    assert_selector "#{DRAWN} [data-draw]", text: "Draw"
    assert_operator seen("#{DRAWN} li.px-row"), :>, seen("#{WON} li.px-row:not(.px-win)") + 40
    assert_operator seen("#{DRAWN} .px-head"), :>, seen("#{DRAWN} li.px-row") + 40
    assert_equal height_of("#{WON} .px-head"), height_of("#{DRAWN} .px-head")
  end

  def style_of(selector, name)
    page.evaluate_script("getComputedStyle(document.querySelector(arguments[0]))[arguments[1]]", selector, name)
  end

  def height_of(selector)
    page.evaluate_script("document.querySelector(arguments[0]).getBoundingClientRect().height", selector).round
  end
end
