# frozen_string_literal: true

require "test_helper"

module Organizer
  # Judge calls and leagues, as they went wrong on the test site (2026-12-26).
  class CallsAndLeagueConfirmedTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
    setup do
      @organizer = event_organizers(:standard_organizer)
      post session_path,
           params: { session: { email_address: users(:organizer_user).email_address, password: "password123" } }
    end

    # --- the stopwatch ---
    test "a stopwatch stopped by mistake goes on from where it was" do
      freeze_time do
        call = call_at_a_table.tap { |c| c.acknowledge!(by: users(:organizer_user)) }
        timer(call, "start")
        travel 2.minutes
        timer(call, "stop")
        travel 5.minutes
        get organizer_tournament_judge_calls_path(@t)
        assert_select "form[action$='/timer'] button", text: I18n.t("organizer.judge_calls.timer_resume")

        timer(call, "start")
        assert_predicate call.reload, :timer_running?
        travel 1.minute
        timer(call, "stop")
        assert_equal 3, call.reload.timer_minutes
      end
    end

    test "Stop pressed by two judges stops it once and does not start it again" do
      call = call_at_a_table.tap { |c| c.acknowledge!(by: users(:organizer_user)) }
      timer(call, "start")
      2.times { timer(call, "stop") }

      assert_predicate call.reload, :timer_stopped?
    end

    test "a stopwatch whose time was given does not start again" do
      call = call_at_a_table.tap { |c| c.acknowledge!(by: users(:organizer_user)) }
      %w[start stop].each { |to| timer(call, to) }
      call.reload.give_time!
      timer(call, "start")

      assert_predicate call.reload, :timer_stopped?
    end

    test "resolving with minutes, the time given already, closes the call and gives nothing more" do
      call = call_at_a_table.tap { |c| c.acknowledge!(by: users(:organizer_user)) }
      %w[start stop].each { |to| timer(call, to) }
      call.reload.give_time!
      given = @pod.reload.extra_time

      patch close_organizer_tournament_judge_call_path(@t, call), params: { minutes: "3" }

      assert_predicate call.reload, :closed?
      assert_equal given, @pod.reload.extra_time
    end

    test "undoing a round closes the calls of its tables" do
      call_at_a_table
      TournamentBuilder.play_round!(@t, winners: { 1 => 0, 2 => 0 })
      second = @t.rounds.create!(type: SwissRound, number: 2, started_at: Time.current)
      calls = second.pods.map { |pod| JudgeCalls::Open.call(event: @t, pod: pod, reason: "x") }
      calls.first.acknowledge!(by: users(:organizer_user))

      delete organizer_tournament_round_path(@t, second)

      assert_not Round.exists?(second.id)
      assert_equal(%w[closed closed], calls.map { |call| call.reload.status })
      get organizer_tournament_judge_calls_path(@t)
      assert_select "[data-judge-over]", text: /Nobody went/, count: 1
    end

    # --- a call nobody answered ---
    test "I'll go on a call that ran out says nobody answered in time" do
      call = call_at_a_table
      call.update_columns(updated_at: 6.minutes.ago) # rubocop:disable Rails/SkipsModelValidations
      call.expire!

      patch acknowledge_organizer_tournament_judge_call_path(@t, call)

      assert_equal I18n.t("flash.alert.judge_call_ran_out"), flash[:alert]
    end

    # --- a league ---
    test "a league's penalty is taken back from the player's sheet, which is drawn again without it" do
      pod = league_table
      loser = pod.event_participants.first
      Infraction.create!(event: @league, player: loser.player, pod: pod, description: "x", penalty: "match_loss")

      get organizer_league_judge_sheet_path(@league, loser, tab: "penalties")
      form = css_select("[data-sheet-penalty] form").first
      assert form, "no way to take it back"
      assert_nil form["data-turbo-frame"], "the window stays as it was behind the new page"
      back = form.css("input[type=hidden]").to_h { |input| [input["name"], input["value"]] }.slice("back", "pod_id")
      delete form["action"], params: back

      assert_redirected_to organizer_league_judge_sheet_path(@league, loser, tab: "penalties")
      follow_redirect!
      assert_select "[data-sheet-penalty]", 0
      delete form["action"], params: back
      assert_redirected_to organizer_league_judge_sheet_path(@league, loser, tab: "penalties")
      assert_empty @league.infractions
      assert_not pod.penalised?(loser)
    end

    test "a league's penalty taken back from the penalties window leads to the league's players" do
      pod = league_table
      loser = pod.event_participants.first
      penalty = Infraction.create!(event: @league, player: loser.player, pod: pod, description: "x",
                                   penalty: "match_loss")

      delete organizer_league_event_participant_infraction_path(@league, loser, penalty)

      assert_redirected_to organizer_league_path(@league, tab: "players")
    end

    test "Start with 3 is refused, and not offered, once the end date has passed" do
      @league = LeagueBuilder.build(players: 4, organizer: @organizer, pods_of_three: true)
      three = @league.event_participants.first(3)
      table = Leagues::Tables::Open.call(league: @league, participant: three.first)
      three.drop(1).each { |player| Leagues::Tables::Join.call(table: table, participant: player) }
      @league.update_columns(end_time: 1.minute.ago) # rubocop:disable Rails/SkipsModelValidations
      delete session_path
      sign_in(three.first.player.user)

      get league_path(@league.slug, tab: "mine")
      assert_select "[data-start-three]", count: 0
      post start_three_league_table_path(@league, table)

      assert_equal I18n.t("leagues.tables.not_allowed.closed"), flash[:alert]
      assert_predicate table.reload, :waiting?
    end

    test "a second correction asked, and a cut with one waiting, say what is the matter" do
      pod = league_table
      first, second = pod.event_participants.first(2)
      Leagues::Tables::Report.call(table: pod.league_table, participant: first, result: "win")
      Leagues::Tables::RequestCorrection.call(table: pod.league_table, participant: first, reason: "a")

      error =
        assert_raises(Leagues::Tables::NotAllowed) do
          Leagues::Tables::RequestCorrection.call(table: pod.league_table, participant: second, reason: "b")
        end
      assert_equal "correction_requested", error.message
      %i[en pt es].each { |locale| assert I18n.exists?("leagues.tables.not_allowed.correction_requested", locale) }

      %w[closing finals].each { |to| patch transition_organizer_league_path(@league), params: { to: to } }
      assert_equal I18n.t("league_desk.e_corrections_pending"), flash[:alert]

      @league.league_tables.update_all(correction_state: nil) # rubocop:disable Rails/SkipsModelValidations
      patch transition_organizer_league_path(@league), params: { to: "finals" }
      assert_equal I18n.t("league_desk.e_still_closing"), flash[:alert]
    end

    private

    def sign_in(user)
      user.update!(password: "password123")
      post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
    end

    def call_at_a_table
      @t = TournamentBuilder.build(players: 8, organizer: @organizer)
      @t.update_columns(swiss_rounds_count: 3) # rubocop:disable Rails/SkipsModelValidations
      @pod = @t.rounds.create!(type: SwissRound, number: 1, started_at: Time.current).pods.first
      JudgeCalls::Open.call(event: @t, pod: @pod, reason: "Rules question")
    end

    def timer(call, to) = patch(timer_organizer_tournament_judge_call_path(@t, call), params: { to: to })

    def league_table
      @league = LeagueBuilder.build(players: 4, organizer: @organizer)
      LeagueBuilder.fill_table!(@league, @league.event_participants.to_a)
    end
  end
end
