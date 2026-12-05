# frozen_string_literal: true

require "test_helper"

# A judge call from a league table (owner, 2026-12-05): Call a judge on the table's live counter tells the league's
# organizer and judges, and the call waits on the organizer's league page until a judge is on it and it is resolved.
class LeagueJudgeCallTest < ActionDispatch::IntegrationTest
  setup do
    @organizer = event_organizers(:standard_organizer)
    @league = LeagueBuilder.build(players: 4, organizer: @organizer)
    @players = @league.event_participants.order(:created_at).to_a
    @user = User.create!(name: @players[0].name, email_address: "judge-#{SecureRandom.hex(4)}@example.com",
                         password: "password123", confirmed_at: Time.current)
    @players[0].update!(player: @user.player)
    @pod = LeagueBuilder.fill_table!(@league, @players)
    @table = @league.league_tables.sole
  end

  test "a player calls a judge from the counter once; the organizer is told" do
    sign_in(@user)
    get league_path(@league, tab: "mine")
    assert_select "dialog.lcx [data-call-judge]", 1

    assert_difference -> { JudgeCall.count }, 1 do
      post judge_league_table_path(@league, @table)
      post judge_league_table_path(@league, @table)
    end
    assert_redirected_to league_path(@league, tab: "mine")
    call = JudgeCall.last
    assert_equal [@league.id, @pod.id, @players[0].id], [call.event_id, call.pod_id, call.event_participant_id]
    assert Notification.exists?(user: @organizer.user, kind: "judge_call", subject: call)

    get league_path(@league, tab: "mine")
    assert_select "dialog.lcx [data-judge-called]", 1
    assert_select "dialog.lcx [data-call-judge]", 0
  end

  test "with the Judge Center off there is no button and no call" do
    @league.update!(judge_center_enabled: false)
    sign_in(@user)
    get league_path(@league, tab: "mine")
    assert_select "[data-call-judge]", 0

    assert_no_difference -> { JudgeCall.count } do
      post judge_league_table_path(@league, @table)
    end
  end

  test "the organizer sees the call on the league page, goes there and resolves it" do
    call = JudgeCalls::Open.call(event: @league, pod: @pod, participant: @players[0], reason: "Judge requested")
    sign_in(@organizer.user)

    get organizer_league_path(@league)
    assert_select "[data-league-judge-call='#{call.id}']", text: /#{@players[0].name}/

    patch acknowledge_judge_call_organizer_league_path(@league, call_id: call.id)
    assert_predicate call.reload, :acknowledged?
    patch close_judge_call_organizer_league_path(@league, call_id: call.id)
    assert_predicate call.reload, :closed?

    get organizer_league_path(@league)
    assert_select "[data-league-judge-call]", 0
  end

  test "the league Settings turn the Judge Center off" do
    sign_in(@organizer.user)
    get edit_organizer_league_path(@league)
    assert_select "input[type=checkbox][name='league[judge_center_enabled]'][checked]"

    patch organizer_league_path(@league), params: { league: { judge_center_enabled: "0" } }
    assert_not @league.reload.judge_center_enabled
  end

  private

  def sign_in(user)
    post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
  end
end
