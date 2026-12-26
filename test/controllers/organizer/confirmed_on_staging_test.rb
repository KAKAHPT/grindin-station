# frozen_string_literal: true

require "test_helper"

module Organizer
  # Faults of a tournament seen on the test site itself (2026-12-26), each as it was pressed there.
  class ConfirmedOnStagingTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
    setup do
      sign_in(users(:organizer_user))
      @t = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
      @t.update_columns(swiss_rounds_count: 2, top_cut_size: 0) # rubocop:disable Rails/SkipsModelValidations
      @round = @t.rounds.create!(type: SwissRound, number: 1, started_at: Time.current)
      @round.update!(published: true)
      @pod, @other = @round.pods.order(:number).to_a
      @seats = @pod.event_participants.to_a
    end

    # --- two of the staff, two winners ---
    test "a result entered on a page that showed none asks first when the table has another by now" do
      result(@seats[0], seen: "none")
      result(@seats[1], seen: "none")

      assert_response :unprocessable_content
      assert_equal @seats[0], winner
      assert_includes flash[:alert], @seats[0].name
      assert_select "input[name=seen][value=?]", @seats[0].id

      result(@seats[1], seen: @seats[0].id)
      assert_equal @seats[1], winner
    end

    test "the same result twice, and a change made on a page that showed the result, go straight in" do
      2.times { result(@seats[0], seen: "none") }
      assert_response :redirect

      result(nil, seen: @seats[0].id)
      assert_response :redirect
      assert(@pod.reload.current_results.all?(Draw))
    end

    test "the table's card and the result window say what they showed" do
      get organizer_tournament_round_path(@t, @round)
      assert_select "#pod_#{@pod.id} form[action$='/results'] input[name=seen][value=none]", count: 5

      result(@seats[2], seen: "none")
      get new_organizer_tournament_round_pod_result_path(@t, @round, @pod)
      assert_select "input[name=seen][value=?]", @seats[2].id
    end

    # --- seats changed over a result ---
    test "two seats are not swapped once one of the tables has its result" do
      result(@seats[0])
      from, to = [@pod, @other].map { |pod| pod.seatings.first }

      patch swap_organizer_tournament_round_seatings_path(@t, @round),
            params: { player: from.event_participant_id, pod: @pod.id, with_player: to.event_participant_id,
                      with_pod: @other.id }

      assert_equal I18n.t("flash.alert.swap_after_result"), flash[:alert]
      assert_equal @seats, @pod.reload.event_participants.to_a
      assert_equal @seats[0], winner
    end

    # --- a table of a round that was undone ---
    test "five minutes for a table that is gone lead to the round there is" do
      pod = undone_table

      patch extra_time_organizer_tournament_round_pod_path(@t, @gone, pod)

      assert_redirected_to organizer_tournament_round_path(@t, @round)
      assert_equal I18n.t("rounds.made_again"), flash[:alert]
    end

    test "a player's report, confirmation or contest at a table that is gone says so on My table" do
      pod = undone_table
      delete session_path
      sign_in(@seats[0].player.user)

      [[play_pod_report_path(@t.slug, pod), { type: "Win", winner_id: @seats[0].id }],
       [play_pod_confirm_path(@t.slug, pod), {}],
       [play_pod_contest_path(@t.slug, pod), { reason: "No" }]].each do |path, params|
        post path, params: params
        assert_redirected_to play_me_path(@t.slug)
        assert_equal I18n.t("results.not_allowed.table_gone"), flash[:alert]
      end
    end

    test "a table of somebody else is still not found" do
      delete session_path
      sign_in(@seats[0].player.user)

      post play_pod_report_path(@t.slug, @other), params: { type: "Win", winner_id: @seats[0].id }

      assert_response :not_found
    end

    # --- everybody confirms, and one left ---
    test "a table where all confirm closes with the confirmations of who is still playing" do
      @t.update!(result_confirmation: "all")
      Results::Report.call(pod: @pod, participant: @seats[0], type: "Win", winner: @seats[0])
      [@seats[1], @seats[2]].each { |seat| Results::Confirm.call(pod: @pod.reload, participant: seat) }
      assert_equal :pending, @pod.reload.report_status

      patch drop_organizer_tournament_event_participant_path(@t, @seats[3]), params: { reason: "drop" }

      assert_equal :completed, @pod.reload.report_status
      assert_equal @seats[0], winner
    end

    test "with one gone before the report, the other three are enough and two are not" do
      @t.update!(result_confirmation: "all")
      Registrations::Drop.call(participant: @seats[3], by: nil)
      Results::Report.call(pod: @pod, participant: @seats[0], type: "Win", winner: @seats[0])

      Results::Confirm.call(pod: @pod.reload, participant: @seats[1])
      assert_equal :pending, @pod.reload.report_status
      Results::Confirm.call(pod: @pod.reload, participant: @seats[2])
      assert_equal :completed, @pod.reload.report_status
    end

    test "nobody's word is taken alone when the other three left" do
      @t.update!(result_confirmation: "all")
      Results::Report.call(pod: @pod, participant: @seats[0], type: "Win", winner: @seats[0])

      @seats.drop(1).each do |seat|
        patch drop_organizer_tournament_event_participant_path(@t, seat), params: { reason: "drop" }
      end

      assert_equal :pending, @pod.reload.report_status
    end

    # --- a judge's step that is refused ---
    test "a judge whose step is refused reads why on the event, not in the settings form" do
      judge = User.create!(name: "Ana", email_address: "ana@example.com", password: "password123")
      event = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer),
                                      state: :registration_open)
      event.update_columns(top_cut_size: 16) # rubocop:disable Rails/SkipsModelValidations
      EventStaff.create!(event: event, user: judge, role: "judge")
      delete session_path
      sign_in(judge)

      patch organizer_tournament_path(event), params: { tournament: { state: "registration_closed" } }

      assert_redirected_to organizer_tournament_path(event)
      assert_includes flash[:alert], "is bigger than the number of players"
      assert_predicate event.reload, :registration_open?
    end

    private

    def sign_in(user)
      user.update!(password: "password123")
      post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
    end

    def result(winner, seen: nil)
      kind = winner ? { type: "Win", event_participant_id: winner.id } : { type: "Draw" }
      post organizer_tournament_round_pod_results_path(@t, @round, @pod), params: { result: kind, seen: seen }.compact
    end

    def winner
      Result.current.find_by(round: @round, type: "Win", event_participant: @pod.event_participants)&.event_participant
    end

    # Round 2 is out and then undone: its table's page is still open somewhere.
    def undone_table
      TournamentBuilder.play_round!(@t, winners: { 1 => 0, 2 => 0 })
      @gone = @t.rounds.create!(type: SwissRound, number: 2, started_at: Time.current)
      @gone.update!(published: true)
      pod = @gone.pods.joins(:seatings).find_by(seatings: { event_participant_id: @seats[0].id })
      assert @gone.undo!
      pod
    end
  end
end
