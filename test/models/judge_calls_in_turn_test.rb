# frozen_string_literal: true

require "test_helper"

# Two judges on one call in the same instant: each request read the call before the other wrote it (two copies here).
# One of them takes the step, the other is refused, and no minute is lost (live tests, 2026-12-26).
class JudgeCallsInTurnTest < ActiveSupport::TestCase
  setup do
    @tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
    @pod = @tournament.rounds.create!(type: SwissRound, number: 1).pods.first
    @call = JudgeCalls::Open.call(event: @tournament, pod: @pod, reason: "Rules question")
    @first, @second =
      %w[Ana Rui].map { |name| User.create!(name: name, email_address: "#{name}@example.com", password: "password123") }
  end

  test "only one of two judges gets the call" do
    ana, rui = copies

    ana.acknowledge!(by: @first)

    assert_raises(ActiveRecord::RecordInvalid) { rui.acknowledge!(by: @second) }
    assert_equal @first, @call.reload.acknowledged_by
  end

  test "a call resolved meanwhile is not given to somebody else" do
    @call.acknowledge!(by: @first)
    ana, rui = copies

    ana.close!(by: @first)

    assert_raises(ActiveRecord::RecordInvalid) { rui.assign!(to: @second) }
    assert_predicate @call.reload, :closed?
  end

  test "two judges resolving with minutes: the first one's go to the table, once" do
    @call.acknowledge!(by: @first)
    ana, rui = copies

    ana.close!(by: @first, minutes: 5)

    assert_raises(ActiveRecord::RecordInvalid) { rui.close!(by: @second, minutes: 3) }
    assert_equal [5, 5], [@pod.reload.extra_time, @call.reload.time_given]
  end

  test "minutes given on resolving add to what the table got meanwhile" do
    @call.acknowledge!(by: @first)
    call = JudgeCall.find(@call.id)
    call.pod.extra_time # read before the +5
    @pod.update!(extra_time: 5)

    call.close!(by: @first, minutes: 3)

    assert_equal 8, @pod.reload.extra_time
  end

  test "the stopwatch pressed by two judges starts once and goes on" do
    @call.acknowledge!(by: @first)
    ana, rui = copies

    ana.start_timer!

    assert_raises(ActiveRecord::RecordInvalid) { rui.start_timer! }
    assert_predicate @call.reload, :timer_running?
  end

  test "a call taken at the last second does not expire" do
    @call.update_columns(created_at: 6.minutes.ago, updated_at: 6.minutes.ago) # rubocop:disable Rails/SkipsModelValidations
    ana, job = copies

    ana.acknowledge!(by: @first)
    job.expire!

    assert_predicate @call.reload, :acknowledged?
  end

  test "a contest added to a call that was already waiting has its own five minutes" do
    travel 4.minutes
    JudgeCalls::Open.call(event: @tournament, pod: @pod, detail: { kind: "contested", text: "I won" })

    travel 2.minutes
    @call.reload.expire!
    assert_predicate @call.reload, :open?
    assert_not_includes JudgeCall.stale, @call

    travel 4.minutes
    assert_includes JudgeCall.stale, @call
    @call.reload.expire!
    assert_predicate @call.reload, :unanswered?
  end

  test "what is added to a waiting call asks for its own look at the clock" do
    assert_enqueued_with(job: JudgeCalls::ExpireJob, args: [@call.id]) do
      JudgeCalls::Open.call(event: @tournament, pod: @pod, reason: "And another thing")
    end
  end

  include ActiveJob::TestHelper

  private

  def copies = Array.new(2) { JudgeCall.find(@call.id).tap { |call| call.pod.extra_time } }
end
