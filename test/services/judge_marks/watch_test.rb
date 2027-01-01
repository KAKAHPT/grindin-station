# frozen_string_literal: true

require "test_helper"

module JudgeMarks
  # A judge says they are watching a table, and leaves it: one table at a time, only while it is being played.
  class WatchTest < ActiveSupport::TestCase
    setup do
      @event = TournamentBuilder.build(players: 12, organizer: event_organizers(:standard_organizer))
      @round = @event.rounds.create!(type: SwissRound, number: 1)
      @round.update!(published: true, started_at: Time.current)
      @first, @second, @third = @round.pods.order(:number).to_a
      @ana, @rui = %w[ana rui].map { |name| judge(name) }
    end

    test "watching a table keeps who, why and since when, and is audited" do
      mark = watch(@first, reason: "slow_play")

      assert_equal [@event, @first, @ana, "watching", "slow_play", nil],
                   [mark.event, mark.pod, mark.user, mark.kind, mark.reason, mark.ended_at]
      line = AuditEvent.find_by!(action: "judge_mark_added")
      assert_equal [@ana, @event, "slow_play"], [line.actor_user, line.event, line.data["reason"]]
    end

    test "going to another table ends the watch of the one before; two judges can watch one table" do
      before = watch(@first)
      watch(@second)
      watch(@second, by: @rui)

      assert_not_nil before.reload.ended_at
      assert_equal [@second, @second], open_marks.map(&:pod)
      assert_equal [@ana, @rui].map(&:id).sort, open_marks.map(&:user_id).sort
    end

    test "the same table again, for another reason, goes on counting" do
      mark = watch(@first, reason: "slow_play")
      again = travel(3.minutes) { watch(@first, reason: "problem") }

      assert_equal [mark.id, "problem"], [again.id, again.reason]
      assert_in_delta mark.created_at, again.reload.created_at, 0.001
    end

    test "a table with its result, of a round closed, undone or not the one being played, is refused" do
      Results::Apply.call(pod: @first, type: "Draw")
      assert_refused(:over) { watch(@first) }

      @round.update_columns(finished_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
      assert_refused(:over) { watch(@second) }

      @round.update_columns(finished_at: nil) # rubocop:disable Rails/SkipsModelValidations
      @event.rounds.create!(type: SwissRound, number: 2).update!(published: true)
      assert_refused(:over) { watch(@second) }

      @round.reload.destroy!
      assert_refused(:gone) { watch(@second) }
      assert_equal 0, JudgeMark.count
    end

    test "a refused table leaves the judge where they were" do
      mark = watch(@first)
      Results::Apply.call(pod: @second, type: "Draw")

      assert_refused(:over) { watch(@second) }
      assert_nil mark.reload.ended_at
    end

    test "a league's game can be watched until it has its result" do
      league = LeagueBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
      pod = LeagueBuilder.fill_table!(league, league.event_participants.to_a)

      assert_predicate Watch.call(event: league, pod: pod, judge: @ana), :persisted?
      Results::Apply.call(pod: pod, type: "Draw")
      assert_refused(:over) { Watch.call(event: league, pod: pod, judge: @rui) }
    end

    test "leaving ends it once, and another judge's watch is only for them and the organizers" do
      EventStaff.create!(event: @event, user: @rui, role: "judge")
      mark = watch(@first)
      assert_refused(:not_yours) { Leave.call(mark: mark, by: @rui) }

      Leave.call(mark: mark, by: @ana)
      assert_not_nil mark.reload.ended_at
      assert_equal @ana, AuditEvent.find_by!(action: "judge_mark_ended").actor_user
      assert_refused(:ended) { Leave.call(mark: mark, by: @ana) }

      Leave.call(mark: watch(@first), by: users(:organizer_user))
      assert_empty open_marks
    end

    test "taking a call or being sent to one at another table ends the watch, at the same table it goes on" do
      watch(@first)
      watch(@second, by: @rui)
      call(@second).acknowledge!(by: @rui)
      assert_equal 2, open_marks.size

      call(@third).acknowledge!(by: @ana)
      assert_equal [@rui], open_marks.map(&:user)

      call(@first).assign!(to: @rui)
      assert_empty open_marks
    end

    test "a call from a player without a table ends the watch too; a call refused does not" do
      watch(@first)
      watch(@second, by: @rui)
      call(nil).acknowledge!(by: @ana)
      assert_equal [@rui], open_marks.map(&:user)

      taken = call(@third)
      taken.acknowledge!(by: @ana)
      assert_raises(ActiveRecord::RecordInvalid) { JudgeCall.find(taken.id).acknowledge!(by: @rui) }
      assert_equal [@rui], open_marks.map(&:user)
    end

    private

    def judge(name)
      User.create!(name: name.capitalize, email_address: "#{name}@example.com", password: "password123")
    end

    def watch(pod, by: @ana, reason: nil) = Watch.call(event: @event, pod: pod, judge: by, reason: reason)
    def open_marks = JudgeMark.open.order(:created_at).to_a

    def assert_refused(reason, &block)
      assert_equal reason, assert_raises(Refused, &block).reason
    end

    def call(pod)
      JudgeCalls::Open.call(event: @event, pod: pod, participant: @first.event_participants.first, reason: "Rules")
    end
  end
end
