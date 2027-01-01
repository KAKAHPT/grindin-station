# frozen_string_literal: true

require "test_helper"

module JudgeMarks
  # Nobody is at a table without its result: said once, its players told once, and taken back.
  class NobodyTest < ActiveSupport::TestCase
    KIND = "table_result_missing"

    setup do
      @event = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
      @round = @event.rounds.create!(type: SwissRound, number: 1)
      @round.update!(published: true, started_at: 80.minutes.ago)
      @pod, @other = @round.pods.order(:number).to_a
      @ana, @rui = %w[Ana Rui].map { |name| judge(name) }
    end

    test "the table's players are told, each once, and it is audited" do
      mark = nobody

      assert_equal [@pod, @ana, "nobody", nil], [mark.pod, mark.user, mark.kind, mark.reason]
      assert_equal @pod.users.ids.sort, notices.pluck(:user_id).sort
      assert_equal [@pod], notices.map(&:subject).uniq
      assert_equal "nobody", AuditEvent.find_by!(action: "judge_mark_added").data["kind"]
    end

    test "guests have no account to be told on, and a table of guests tells nobody" do
      @pod.event_participants.each { |entry| entry.player.update!(user: nil, guest_name: "Guest #{entry.id}") }
      nobody

      assert_empty notices
      assert_empty Nobody.told([@pod.id])
    end

    test "a second judge finds it said; the first one pressing again changes nothing" do
      mark = nobody
      assert_equal mark, nobody

      refused = assert_raises(Refused) { nobody(by: @rui) }
      assert_equal [:taken, "Ana"], [refused.reason, refused.name]
      assert_equal [mark], JudgeMark.open.to_a
      assert_equal 4, notices.count
    end

    test "undone and pressed again within five minutes nobody is told twice; later they are" do
      Undo.call(mark: nobody, by: @rui)
      assert_empty JudgeMark.open
      Undo.call(mark: nobody, by: @ana)
      assert_equal 4, notices.count

      notices.update_all(created_at: 5.minutes.ago) # rubocop:disable Rails/SkipsModelValidations
      nobody
      assert_equal 8, notices.count
    end

    test "a table with its result is refused and nobody is told; so is taking the mark back then, or twice" do
      mark = nobody
      Results::Apply.call(pod: @other, type: "Draw")
      assert_equal(:over, assert_raises(Refused) { nobody(pod: @other) }.reason)
      assert_equal 4, notices.count

      Undo.call(mark: mark, by: @ana)
      assert_equal(:ended, assert_raises(Refused) { Undo.call(mark: mark, by: @ana) }.reason)
      again = nobody
      Results::Apply.call(pod: @pod, type: "Draw")
      assert_equal(:over, assert_raises(Refused) { Undo.call(mark: again, by: @ana) }.reason)
    end

    test "before the round starts nobody can have a result: refused, and nobody is told" do
      @round.update!(started_at: nil)

      assert_equal(:not_started, assert_raises(Refused) { nobody }.reason)
      assert_empty notices
      assert_empty JudgeMark.all
    end

    test "in a canceled event no table is being played: refused, and nobody is told" do
      stale = Tournament.find(@event.id)
      @event.update_columns(state: "canceled") # rubocop:disable Rails/SkipsModelValidations

      assert_equal(:over, assert_raises(Refused) { Nobody.call(event: stale, pod: @pod, judge: @ana) }.reason)
      assert_equal(:over, assert_raises(Refused) { Watch.call(event: stale, pod: @pod, judge: @ana) }.reason)
      assert_empty notices
    end

    test "a result waiting for the other players is no result yet" do
      @pod.update!(pending_result: { "type" => "Draw" })

      assert_predicate nobody, :persisted?
    end

    test "the players hear it only once it is saved" do
      ActiveJob::Base.queue_adapter.enqueued_jobs.clear
      JudgeMark.transaction do
        nobody
        raise ActiveRecord::Rollback
      end

      assert_empty notices
      assert_empty(ActiveJob::Base.queue_adapter.enqueued_jobs.select { |job| job["job_class"].include?("Notif") })
    end

    private

    def judge(name) = User.create!(name: name, email_address: "#{name}@example.com", password: "password123")
    def nobody(pod: @pod, by: @ana) = Nobody.call(event: @event, pod: pod, judge: by)
    def notices = Notification.where(kind: KIND)
  end
end
