# frozen_string_literal: true

require "test_helper"

module Organizer
  # The Judge Center as a desk: giving calls to judges, calls nobody answers, the bell switch and the round's
  # tables (penalties, extra time).
  class JudgeCenterDeskTest < ActionDispatch::IntegrationTest
    setup do
      @tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
      @round = @tournament.rounds.create!(type: SwissRound, number: 1)
      @pod = @round.pods.first
      @users = { "organizer" => users(:organizer_user) }
      %w[judge scorekeeper].each do |role|
        user = User.create!(name: role.capitalize, email_address: "#{role}-#{SecureRandom.hex(3)}@example.com",
                            password: "password123")
        EventStaff.create!(event: @tournament, user: user, role: role)
        @users[role] = user
      end
      @call = JudgeCalls::Open.call(event: @tournament, pod: @pod, participant: @pod.event_participants.first,
                                    reason: "Stack question")
    end

    test "the head judge gives a call to one of the event's judges, who shows as busy at that table" do
      sign_in_as("organizer")
      patch assign_organizer_tournament_judge_call_path(@tournament, @call), params: { user_id: @users["judge"].id }

      assert_redirected_to organizer_tournament_judge_calls_path(@tournament)
      assert_equal @users["judge"], @call.reload.acknowledged_by
      assert @call.acknowledged?
      follow_redirect!
      assert_select "[data-judge-call=acknowledged] [data-judge-on-call]", text: "Judge"
      assert_select "[data-judge=busy]", minimum: 1
    end

    test "a call cannot be given to someone who is not a judge of the event" do
      sign_in_as("organizer")
      patch assign_organizer_tournament_judge_call_path(@tournament, @call),
            params: { user_id: @users["scorekeeper"].id }

      assert_equal I18n.t("flash.alert.judge_call_closed"), flash[:alert]
      assert @call.reload.open?
    end

    test "a call nobody takes in five minutes leaves the queue and stays in the history as unanswered" do
      travel JudgeCall::ANSWER_WINDOW + 1.second do
        sign_in_as("judge")
        get organizer_tournament_judge_calls_path(@tournament)

        assert @call.reload.unanswered?
        assert_select "[data-judge-call=open]", count: 0
        assert_select "[data-judge-over=unanswered]", text: /No answer/
      end
    end

    test "a resolved call shows in the history in green" do
      @call.acknowledge!(by: @users["judge"])
      @call.close!(by: @users["judge"])
      sign_in_as("judge")
      get organizer_tournament_judge_calls_path(@tournament)

      assert_select "[data-judge-over=closed] span.text-ok"
    end

    test "a call is not expired before the five minutes, nor once a judge took it" do
      @call.expire!
      assert @call.reload.open?

      @call.acknowledge!(by: @users["judge"])
      travel(JudgeCall::ANSWER_WINDOW + 1.minute) { @call.expire! }
      assert @call.reload.acknowledged?
    end

    test "a new call rings the event's judges, but those who turned their bell off" do
      sign_in_as("judge")
      patch bell_organizer_tournament_judge_calls_path(@tournament)
      assert_equal I18n.t("flash.notice.judge_bell_off"), flash[:notice]

      assert_no_difference -> { @users["judge"].notifications.count } do
        assert_difference -> { @users["organizer"].notifications.count }, 1 do
          JudgeCalls::Open.call(event: @tournament, participant: @pod.event_participants.last, reason: "again")
        end
      end

      patch bell_organizer_tournament_judge_calls_path(@tournament)
      assert_equal I18n.t("flash.notice.judge_bell_on"), flash[:notice]
      assert_not @tournament.judge_call_mutes.exists?(user: @users["judge"])
    end

    test "the round's tables show with penalty and extra time buttons, and extra time comes back off" do
      @round.update!(published: true, started_at: Time.current)
      other = @round.pods.where.not(id: @pod.id).first
      sign_in_as("judge")
      patch extra_time_organizer_tournament_round_pod_path(@tournament, @round, other), params: { back: "judge" }
      assert_redirected_to organizer_tournament_judge_calls_path(@tournament)
      assert_equal 5, other.reload.extra_time

      follow_redirect!
      assert_select "[data-judge-table='#{other.number}']" do
        assert_select "[data-judge-penalty]", count: other.seatings.count
        assert_select "[data-judge-extra]", text: /5/
        assert_select "[data-judge-remove-time]"
      end
      # Call and Add time are the table's main actions: white buttons with dark text.
      assert_select "[data-judge-table='#{other.number}'] [data-judge-open-call].btn-primary"
      assert_select "[data-judge-table='#{other.number}'] [data-time-menu] > summary.btn-primary"
      # Extra time stands out in red, so nobody misses it at the table.
      assert_select "[data-judge-extra] span", text: /5/ do |chips|
        chips.each { |chip| assert_includes chip["class"], RosterHelper::DESK_CHIP_TONES.fetch(:alert) }
      end

      2.times do
        patch extra_time_organizer_tournament_round_pod_path(@tournament, @round, other), params: { minutes: -5 }
      end
      assert_equal 0, other.reload.extra_time
    end

    private

    def sign_in_as(role)
      user = @users.fetch(role)
      post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
    end
  end
end
