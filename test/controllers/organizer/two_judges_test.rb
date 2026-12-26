# frozen_string_literal: true

require "test_helper"

module Organizer
  # What the judge who comes second reads, and +5 minutes pressed by two people.
  class TwoJudgesTest < ActionDispatch::IntegrationTest
    setup do
      @t = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
      @round = @t.rounds.create!(type: SwissRound, number: 1)
      @pod = @round.pods.first
      @call = JudgeCalls::Open.call(event: @t, pod: @pod, reason: "Rules question")
      @ana = User.create!(name: "Ana", email_address: "ana@example.com", password: "password123")
      post session_path,
           params: { session: { email_address: users(:organizer_user).email_address, password: "password123" } }
    end

    test "I'm going on a call another judge took says who has it" do
      @call.acknowledge!(by: @ana)

      patch acknowledge_organizer_tournament_judge_call_path(@t, @call)

      assert_equal I18n.t("flash.alert.judge_call_taken", name: "Ana"), flash[:alert]
      assert_equal @ana, @call.reload.acknowledged_by
    end

    test "I'm going on a call that is over says it was handled" do
      @call.close!(by: @ana)

      patch acknowledge_organizer_tournament_judge_call_path(@t, @call)

      assert_equal I18n.t("flash.alert.judge_call_closed"), flash[:alert]
    end

    test "five more minutes add to what the table has now, not to what the page had read" do
      stale_pods_once(-> { Pod.where(id: @pod.id).update_all(extra_time: 5) }) do # rubocop:disable Rails/SkipsModelValidations
        patch extra_time_organizer_tournament_round_pod_path(@t, @round, @pod)
      end

      assert_equal 10, @pod.reload.extra_time
    end

    private

    # Somebody else's press lands right after this request read the table, before it writes.
    def stale_pods_once(other, &block)
      landed = false
      read =
        lambda do |*, payload|
          next if landed || payload[:name] != "Pod Load"

          landed = true
          other.call
        end
      ActiveSupport::Notifications.subscribed(read, "sql.active_record", &block)
    end
  end
end
