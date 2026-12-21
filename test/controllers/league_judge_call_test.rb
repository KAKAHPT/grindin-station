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
    assert_redirected_to league_path(@league.slug, tab: "mine")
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

  test "the organizer is told on every tab and works the call in the league's Judge Center" do
    call = JudgeCalls::Open.call(event: @league, pod: @pod, participant: @players[0], reason: "Judge requested")
    sign_in(@organizer.user)

    get organizer_league_path(@league, tab: "players")
    assert_select "[data-league-judge-waiting]", text: /1/
    assert_select "[data-league-judge-waiting] a[href='#{organizer_league_path(@league, tab: 'judge')}']"

    # The tournaments' Judge Center, as a tab: the call card names the game, the table is in play.
    get organizer_league_path(@league, tab: "judge")
    assert_response :success
    assert_select "[data-league-judge-waiting]", 0
    assert_select "[data-judge-center] [data-judge-call='open']", text: /#{@pod.round.display_name}/
    assert_select "[data-judges] [data-judge='free']", minimum: 1

    patch acknowledge_organizer_league_judge_call_path(@league, call)
    assert_redirected_to organizer_league_path(@league, tab: "judge")
    assert_predicate call.reload, :acknowledged?

    # The judge's stopwatch and the table's extra time work as in a tournament; the players see it on the counter.
    patch timer_organizer_league_judge_call_path(@league, call)
    assert call.reload.timer_running?
    patch extra_time_organizer_league_round_pod_path(@league, @pod.round, @pod, back: "judge")
    assert_redirected_to organizer_league_path(@league, tab: "judge")
    assert_equal 5, @pod.reload.extra_time
    get new_organizer_league_round_pod_infraction_path(@league, @pod.round, @pod,
                                                       player_id: @players[1].player_id, back: "judge")
    assert_response :success

    patch close_organizer_league_judge_call_path(@league, call)
    assert_predicate call.reload, :closed?
    get organizer_league_path(@league, tab: "judge")
    assert_select "[data-judge-history] [data-judge-over='closed']", 1
  end

  test "a scorekeeper has no Judge Center tab" do
    scorekeeper = User.create!(name: "Score Keeper", email_address: "sk-#{SecureRandom.hex(4)}@example.com",
                               password: "password123", confirmed_at: Time.current)
    @league.event_staff.create!(user: scorekeeper, role: "scorekeeper")
    sign_in(scorekeeper)
    get organizer_league_path(@league, tab: "judge")
    assert_select "[data-judge-center]", 0
    assert_select "[data-tab-page='tables']"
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
