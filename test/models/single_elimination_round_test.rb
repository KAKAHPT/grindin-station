# frozen_string_literal: true

require "test_helper"

class SingleEliminationRoundTest < ActiveSupport::TestCase
  setup do
    @event = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
    @event.update_columns(swiss_rounds_count: 1, top_cut_size: 4) # rubocop:disable Rails/SkipsModelValidations
    @event.rounds.create!(type: SwissRound, number: 1)
    TournamentBuilder.play_round!(@event, winners: { 1 => 0, 2 => 0 })
    @cut = @event.rounds.create!(type: SingleEliminationRound, number: 2)
  end

  test "an event has one cut round of each number" do
    assert_no_difference -> { Round.count } do
      assert_not_predicate @event.rounds.create(type: SingleEliminationRound, number: 2), :persisted?
    end
  end

  test "closing a round that is closed already changes nothing" do
    winner = @cut.pods.sole.seatings.first.event_participant
    Results::Apply.call(pod: @cut.pods.sole, type: "Win", winner: winner)
    stale = Round.find(@cut.id)
    assert Round.find(@cut.id).close!
    closed_at = @cut.reload.finished_at

    assert_not stale.close!
    assert_equal closed_at, @cut.reload.finished_at
    assert_equal 2, @event.reload.rounds_count
  end
end
