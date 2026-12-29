# frozen_string_literal: true

require "test_helper"

module Organizer
  # A tournament's Judge Center keeps its rounds: each one's tables, and a window with what was recorded in it or in
  # all of them.
  class JudgeCenterRoundsTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
    setup do
      @event = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer), state: :swiss)
      @first = round(1, finished_at: 1.hour.ago)
      @second = round(2)
      @judge = User.create!(name: "Jo Judge", email_address: "jo-#{SecureRandom.hex(3)}@example.com",
                            password: "password123")
      @event.event_staff.create!(user: @judge, role: "judge")
      sign_in_as(@judge)
    end

    test "while it is played the page is the round being played, with the earlier rounds a click away" do
      get center

      assert_select "[data-judge-center]"
      assert_select "[data-judge-past-round]", 0
      assert_equal ["Round 1", "Round 2"], css_select("[data-judge-rounds] .pill-seg a").map(&:text)
      assert_select "[data-judge-rounds] .pill-seg a[aria-current=page][href=?]", center, { text: "Round 2" },
                    "its link has no number: the page goes on to the next round by itself"
    end

    test "an earlier round shows its own tables, with no call and no minutes to add" do
      infraction(@first, "game_loss")
      get center(round: 1)

      assert_select "[data-judge-center]", 0
      assert_select "[data-judge-past-round] h2", text: "Tables of round 1"
      assert_select "[data-judge-past-round] [data-judge-table]", 2
      assert_select "[data-judge-past-round] [data-penalty=game_loss]", 1
      assert_select "[data-judge-past-round] form", 0
      assert_select "[data-judge-rounds] .pill-seg a[aria-current=page]", text: "Round 1"
    end

    test "the round being played and a round that is not there open the page as it is worked" do
      [2, 9, "zz"].each do |number|
        get center(round: number)
        assert_select "[data-judge-center]", 1, number
      end
    end

    test "once the tournament is over the page is the last round, to look at" do
      finish
      get center

      assert_select "[data-judge-center]", 0
      assert_select "[data-judge-past-round] h2", text: "Tables of round 2"
      assert_select "[data-judge-rounds] .pill-seg a[aria-current=page]", text: "Round 2"
    end

    test "a call still open when the tournament ends can still be dealt with" do
      call = JudgeCall.create!(event: @event, pod: @second.pods.first, status: "open", reason: "Rules")
      finish
      call.update_columns(status: "open", closed_at: nil) # rubocop:disable Rails/SkipsModelValidations
      get center

      assert_select "[data-judge-center] [data-judge-waiting-count]", text: "1"
    end

    test "the window shows what happened in the round" do
      pod = @first.pods.order(:number).first
      infraction(@first, "warning")
      infraction(@second, "game_loss")
      JudgeCall.create!(event: @event, pod: pod, participant: pod.event_participants.first, status: "closed",
                        reason: "Missed trigger", acknowledged_by: @judge, created_at: 71.minutes.ago,
                        acknowledged_at: 70.minutes.ago, closed_at: 66.5.minutes.ago, time_given: 4)
      JudgeNote.create!(event: @event, user: @judge, pod: pod, round_number: 1, table_number: pod.number,
                        body: "Slow table")

      get center(round: 1)
      window = css_select("a[data-see-infractions][data-turbo-frame=modal]").sole["href"]
      get window

      assert_equal ["Infractions", "Judge calls", "Notes and deck checks"], css_select(".jl h4").map(&:text)
      assert_select "[data-log-row=infraction]", 1 do
        assert_select "b", text: pod.event_participants.first.name
        assert_select "[data-penalty=warning]", text: "Warning"
      end
      assert_select "[data-log-row=call]", text: /Missed trigger\s*Took 4 min.*Jo Judge/m
      assert_select "[data-log-row=note]", text: /Slow table/
      assert_select ".pill-seg a[aria-current=page]", text: "Round 1"
    end

    test "All rounds has every infraction, the latest round first, also one given with no table" do
      infraction(@first, "warning")
      infraction(@second, "game_loss")
      Infraction.create!(event: @event, player: @event.event_participants.first.player, kind: "unsporting_conduct",
                         category: "minor", penalty: "warning", description: "Rude", given_by: @judge)
      get log(round: 1, all: 1)

      assert_equal ["Round 2", "Round 1", "No table"], css_select(".jl h4").map(&:text)
      assert_select "[data-log-row=infraction]", 3
      assert_select ".pill-seg a[aria-current=page]", text: "All rounds"
      assert_select ".pill-seg a[href=?]", log(round: 1), text: "Round 1"
    end

    test "nothing recorded says so" do
      get log(round: 1)
      assert_equal ["No infractions in this round.", "No judge calls in this round."],
                   css_select(".jl [data-empty-note]").map(&:text)
      get log(all: 1)
      assert_equal ["No infractions in this event."], css_select(".jl [data-empty-note]").map(&:text)
    end

    test "the window has the document to export once the tournament is over, not before" do
      get log(round: 1)
      assert_select "a[data-infraction-document]", 0
      finish
      get log(round: 1)
      assert_select "a[data-infraction-document][target=_blank][href=?]",
                    organizer_tournament_infraction_document_path(@event), text: "Export infraction document"
    end

    test "players go by the names the event shows" do
      pod = @first.pods.order(:number).first
      player = pod.event_participants.first
      infraction(@first, "warning")
      @event.update_columns(player_names: "discord") # rubocop:disable Rails/SkipsModelValidations
      player.player.user.identities.create!(provider: "discord", uid: SecureRandom.hex(4), name: "disc_name")

      get log(round: 1)
      assert_select "[data-log-row=infraction] b", text: "disc_name"
    end

    test "only the event's organizers and judges open the window" do
      sign_in_as(users(:organizer_user))
      get log(round: 1)
      assert_response :success

      sign_in_as(users(:player_one))
      get log(round: 1)
      assert_response :redirect
    end

    test "a penalty given at an earlier round's table comes back to that round" do
      give_penalty(@first.pods.order(:number).first)
      assert_redirected_to center(round: 1)
    end

    test "while a judge is on a call there, it comes back to the page with the call" do
      pod = @first.pods.order(:number).first
      JudgeCall.create!(event: @event, pod: pod, status: "acknowledged", reason: "Rules", acknowledged_by: @judge)
      give_penalty(pod)
      assert_redirected_to center
    end

    private

    def give_penalty(pod)
      post organizer_tournament_round_pod_infractions_path(@event, pod.round, pod), params: {
        back: "judge", infraction: { player_id: pod.event_participants.first.player_id, pod_id: pod.id,
                                     kind: "tournament_errors", category: "slow_play",
                                     penalty: "warning", description: "Slow" }
      }
    end

    def sign_in_as(user)
      post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
    end

    def center(**) = organizer_tournament_judge_calls_path(@event, **)
    def log(**) = organizer_tournament_infraction_log_path(@event, **)
    def finish = @event.update_columns(state: "finished") # rubocop:disable Rails/SkipsModelValidations

    def round(number, finished_at: nil)
      @event.rounds.create!(type: SwissRound, number: number).tap do |round|
        round.update_columns(published: true, started_at: 2.hours.ago, finished_at: finished_at) # rubocop:disable Rails/SkipsModelValidations
      end
    end

    def infraction(round, penalty)
      pod = round.pods.order(:number).first
      Infraction.create!(event: @event, player: pod.event_participants.first.player, pod: pod, given_by: @judge,
                         kind: "tournament_errors", category: "slow_play", penalty: penalty,
                         description: "Two warnings")
    end
  end
end
