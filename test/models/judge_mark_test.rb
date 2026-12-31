# frozen_string_literal: true

require "test_helper"

class JudgeMarkTest < ActiveSupport::TestCase
  setup do
    @event = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
    @first, @second = @event.rounds.create!(type: SwissRound, number: 1).pods.order(:number).to_a
    @judge = users(:organizer_user)
  end

  test "a judge watches one table at a time, for one of the reasons or none" do
    mark(@first, reason: "slow_play")

    assert_raises(ActiveRecord::RecordNotUnique) { JudgeMark.transaction(requires_new: true) { mark(@second) } }
    @event.judge_marks.open.sole.update!(ended_at: Time.current)
    assert_predicate mark(@second), :persisted?
    assert_not JudgeMark.new(event: @event, pod: @first, user: @judge, kind: "watching", reason: "tired").valid?
  end

  test "nobody at a table is said once, with no reason" do
    mark(@first, kind: "nobody")

    assert_raises(ActiveRecord::RecordNotUnique) do
      JudgeMark.transaction(requires_new: true) { mark(@first, kind: "nobody") }
    end
    assert_not JudgeMark.new(event: @event, pod: @second, kind: "nobody", reason: "problem").valid?
    assert_not JudgeMark.new(event: @event, pod: @second, kind: "asleep").valid?
  end

  test "the marks go with their table and with their event" do
    mark(@first)
    @first.destroy!
    assert_equal 0, JudgeMark.count

    mark(@second)
    @event.destroy!
    assert_equal 0, JudgeMark.count
  end

  private

  def mark(pod, kind: "watching", reason: nil)
    JudgeMark.create!(event: @event, pod: pod, user: @judge, kind: kind, reason: reason)
  end
end
