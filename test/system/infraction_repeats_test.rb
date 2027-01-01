# frozen_string_literal: true

require "application_system_test_case"

# The penalty form in a browser: the line of a repeat follows the chosen category and penalty, and its button puts the
# guide's penalty in the field.
class InfractionRepeatsTest < ApplicationSystemTestCase
  setup do
    @event = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
    round = @event.rounds.create!(type: SwissRound, number: 1)
    round.update!(published: true, started_at: Time.current)
    pod = round.pods.order(:number).first
    @player = pod.event_participants.first.player
    Infraction.create!(event: @event, player: @player, pod: pod, kind: "tournament_errors", category: "slow_play",
                       description: "x", given_by: users(:organizer_user))
    sign_in_as(users(:organizer_user))
  end

  test "the line comes with its category, the button changes the penalty and the penalty is saved" do
    visit organizer_tournament_judge_calls_path(@event)
    first("[data-seat-menu] summary").click
    click_link "Give penalty"
    assert_field "infraction[penalty]", with: "warning"
    assert_no_selector "[data-repeat]"

    choose_in "infraction[category]", "Slow play"
    assert_selector "[data-repeat=slow_play]", text: "Second warning for slow play."
    choose_in "infraction[penalty]", "Match loss"
    assert_no_selector "[data-repeat]"
    choose_in "infraction[penalty]", "Warning"
    fill_in "infraction[description]", with: "Third minute of the same decision"
    click_button "Change to game loss"

    assert_no_selector "[data-repeat]"
    assert_field "infraction[penalty]", with: "game_loss"
    assert_field "infraction[category]", with: "slow_play"
    assert_field "infraction[description]", with: "Third minute of the same decision"
    assert_equal "infraction[penalty]", page.evaluate_script("document.activeElement.name")
    choose_in "infraction[kind]", "Tournament errors"
    click_button "Record infraction"

    assert_text I18n.t("flash.notice.infraction_added")
    assert_equal %w[game_loss warning], Infraction.where(player: @player).pluck(:penalty).sort
  end

  private

  # The site's own list, as a person chooses.
  def choose_in(field, option)
    find("select[name='#{field}']").click
    find("[data-choice-list] .cl-row", text: option, exact_text: true).click
  end
end
