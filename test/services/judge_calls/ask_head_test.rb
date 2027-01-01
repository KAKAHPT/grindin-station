# frozen_string_literal: true

require "test_helper"

module JudgeCalls
  # The judge at a call passes it to the head judge with what they ruled, and what becomes of it then.
  class AskHeadTest < ActiveSupport::TestCase # rubocop:disable Metrics/ClassLength
    setup do
      @event = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
      @round = @event.rounds.create!(type: SwissRound, number: 1)
      @round.update!(published: true, started_at: Time.current)
      @pod, @other = @round.pods.order(:number).to_a
      @owner = users(:organizer_user)
      @miguel, @rui, @teresa = ["Miguel Sá", "Rui Lima", "Teresa Gil"].map { |name| judge(name) }
      @event.event_staff.find_by!(user: @teresa).update!(head_judge: true)
      @call = Open.call(event: @event, pod: @pod, reason: "Do they agree?")
      @call.acknowledge!(by: @miguel)
      Notification.delete_all
    end

    test "the call goes to the head judge with the ruling, its clock going on, and is audited" do
      since = @call.acknowledged_at
      travel 3.minutes
      assert_equal @teresa, ask(ruling: "  It does not\r\nresolve. ", appeal: true)

      @call.reload
      assert_equal [@miguel, @teresa, "It does not resolve.", true, nil],
                   [@call.asked_by, @call.acknowledged_by, @call.ruling, @call.appeal, @call.ruling_outcome]
      assert_equal since.to_i, @call.acknowledged_at.to_i
      assert_in_delta Time.current, @call.asked_at, 2
      assert_equal "head_judge", @call.asked_of
      line = AuditEvent.find_by!(action: "judge_call_asked_head")
      assert_equal [@miguel, @call, @teresa.id, true],
                   [line.actor_user, line.subject, line.data["to"], line.data["appeal"]]
    end

    test "only the head judge is told, also with the event's judge calls turned off" do
      @event.judge_call_mutes.create!(user: @teresa)
      ask

      notice = Notification.sole
      assert_equal ["head_judge_asked", @teresa, @call], [notice.kind, notice.user, notice.subject]
    end

    test "without a head judge it goes to the event's owner; one taken off the Staff is not asked" do
      @event.event_staff.find_by!(user: @teresa).destroy!

      assert_equal @owner, ask
      assert_equal ["organizer", @owner], [@call.reload.asked_of, @call.acknowledged_by]
    end

    test "being asked ends the watch at another table" do
      JudgeMarks::Watch.call(event: @event, pod: @other, judge: @teresa)
      ask

      assert_empty JudgeMark.open
    end

    test "pressed twice by the same judge it is asked once; anybody else hears who has it" do
      2.times { ask }
      assert_equal 1, Notification.count

      assert_equal([:passed, "Teresa Gil"], refusal { ask(by: @rui, ruling: "It resolves") })
      assert_equal @miguel, @call.reload.asked_by
    end

    test "nothing is asked without a ruling, nor with one over 300 characters" do
      assert_equal(:ruling, refusal { ask(ruling: " \n ") }.first)
      assert_equal(:ruling, refusal { ask(ruling: "a" * 301) }.first)
      assert_nil @call.reload.asked_at
      assert_empty Notification.all

      ask(ruling: "a" * 300)
      assert_equal 300, @call.reload.ruling.size
    end

    test "nobody asks themself, nor for a call the head judge has already" do
      assert_equal(:yourself, refusal { ask(by: @teresa) }.first)
      @call.assign!(to: @teresa)
      assert_equal([:taken, "Teresa Gil"], refusal { ask })
    end

    test "a call nobody took yet, or one that is over, is refused" do
      waiting = Open.call(event: @event, pod: @other, reason: "Rules")
      assert_equal(:waiting, refusal { ask(call: waiting) }.first)

      @call.close!(by: @miguel)
      assert_equal(:over, refusal { ask }.first)
    end

    test "it closes only with what became of the ruling, said by who has it or an organizer" do
      ask
      [[@teresa, nil], [@teresa, "maybe"], [@miguel, "kept"], [@rui, "changed"]].each do |by, outcome|
        assert_equal([:passed, "Teresa Gil"], refusal { @call.close!(by: by, outcome: outcome, minutes: 3) })
      end
      assert_equal [0, "acknowledged"], [@pod.reload.extra_time, @call.reload.status]

      @call.close!(by: @teresa, outcome: "kept", minutes: 3)
      assert_equal ["closed", "kept", @teresa, 3],
                   [@call.status, @call.ruling_outcome, @call.acknowledged_by, @pod.reload.extra_time]
    end

    test "an organizer who decides is the one it is kept under" do
      ask
      @call.close!(by: @owner, outcome: "changed")

      assert_equal ["changed", @owner, @miguel], [@call.ruling_outcome, @call.acknowledged_by, @call.asked_by]
    end

    test "an outcome says nothing on a call that was not passed on" do
      @call.close!(by: @miguel, outcome: "kept")

      assert_equal ["closed", nil], [@call.status, @call.ruling_outcome]
    end

    test "who has it, or an organizer, gives it to another judge, with the ruling and who asked kept" do
      ask
      assert_equal([:passed, "Teresa Gil"], refusal { @call.assign!(to: @rui, by: @miguel) })
      assert_equal([:passed, "Teresa Gil"], refusal { @call.assign!(to: @miguel, by: @teresa) })

      @call.assign!(to: @rui, by: @teresa)
      assert_equal [@rui, @miguel, "No"], [@call.acknowledged_by, @call.asked_by, @call.ruling]
      assert_equal(:passed, refusal { @call.close!(by: @teresa, outcome: "kept") }.first)
      @call.assign!(to: @teresa, by: @owner)
      @call.close!(by: @teresa, outcome: "kept")
    end

    test "with the head judge off the Staff meanwhile the organizer still decides" do
      ask
      @event.event_staff.find_by!(user: @teresa).destroy!

      @call.close!(by: @owner, outcome: "kept")
      assert_equal "kept", @call.reload.ruling_outcome
    end

    test "the judge who asked takes the request back, settles the call or asks again, and it is audited" do
      ask(appeal: true)
      since = @call.acknowledged_at
      TakeBack.call(call: @call, by: @miguel)
      assert_equal ["acknowledged", @miguel, nil, nil, nil, false, nil],
                   [@call.reload.status, @call.acknowledged_by, @call.asked_by, @call.asked_at, @call.ruling,
                    @call.appeal, @call.asked_of]
      assert_equal since.to_i, @call.acknowledged_at.to_i
      assert_equal @miguel, AuditEvent.find_by!(action: "judge_call_taken_back").actor_user

      @event.event_staff.find_by!(user: @teresa).destroy!
      assert_equal @owner, ask
      assert_equal "organizer", @call.reload.asked_of
      TakeBack.call(call: @call, by: @miguel)
      @call.close!(by: @miguel)
      assert_equal ["closed", nil], [@call.reload.status, @call.ruling_outcome]
    end

    test "only the judge who asked takes it back, once, and only while it is not decided" do
      ask
      assert_equal([:passed, "Teresa Gil"], refusal { TakeBack.call(call: @call, by: @rui) })
      2.times { TakeBack.call(call: @call, by: @miguel) }
      assert_equal 1, AuditEvent.where(action: "judge_call_taken_back").count

      ask
      @call.close!(by: @teresa, outcome: "kept")
      assert_equal(:over, refusal { TakeBack.call(call: @call, by: @miguel) }.first)
      assert_equal ["kept", @miguel], [@call.reload.ruling_outcome, @call.asked_by]
    end

    test "a head judge whose account is gone or blocked is not asked; with nobody left there is no button" do
      @teresa.update_columns(blocked_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
      assert_equal @owner, Desk.new(@event).head
      @teresa.update_columns(blocked_at: nil) # rubocop:disable Rails/SkipsModelValidations
      Accounts::Anonymize.call(user: @teresa)
      assert_equal ["organizer", @owner], [Desk.new(@event).head_kind, Desk.new(@event).head]
      assert_equal @owner, ask

      TakeBack.call(call: @call, by: @miguel)
      Accounts::Anonymize.call(user: @owner)
      assert_not Desk.new(@event.reload).ask_head?(@call, @miguel)
      assert_equal(:yourself, refusal { ask }.first)
    end

    test "what ends the call by itself needs no outcome" do
      ask
      @call.settle!(by: @miguel)
      assert_equal ["closed", nil, @teresa], [@call.status, @call.ruling_outcome, @call.acknowledged_by]

      second = Open.call(event: @event, pod: @other, reason: "Rules").tap { |call| call.acknowledge!(by: @miguel) }
      ask(call: second)
      JudgeCall.table_gone([@other.id], @event)
      assert_equal ["closed", nil], [second.reload.status, second.ruling_outcome]
      assert_predicate second, :valid?
    end

    private

    def judge(name)
      User.create!(name: name, email_address: "#{SecureRandom.hex(4)}@example.com", password: "password123")
        .tap { |user| EventStaff.create!(event: @event, user: user, role: "judge") }
    end

    def ask(call: @call, by: @miguel, ruling: "No", appeal: false)
      AskHead.call(call: call, by: by, ruling: ruling, appeal: appeal)
    end

    def refusal(&block)
      assert_raises(Refused, &block).then { |refused| [refused.reason, refused.name] }
    end
  end
end
