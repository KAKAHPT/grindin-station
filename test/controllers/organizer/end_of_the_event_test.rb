# frozen_string_literal: true

require "test_helper"

module Organizer
  # The cut and the final places, as they went wrong on the test site (2026-12-26).
  class EndOfTheEventTest < ActionDispatch::IntegrationTest
    setup do
      post session_path,
           params: { session: { email_address: users(:organizer_user).email_address, password: "password123" } }
    end

    # --- a cut bigger than who is left ---
    test "a cut whose tables would have two players is made with the largest size that is full" do
      after_the_swiss(players: 16, cut: 16, leave: 8)

      cut!

      assert_equal([4], @t.rounds.max_by(&:number).pods.map { |pod| pod.seatings.count })
      assert_equal 4, @t.top_cut_size
      assert_equal I18n.t("flash.notice.cut_made_smaller", size: 4, was: 16), flash[:notice]
    end

    test "undone, the announced cut is back, also after the event was finished and opened again" do
      [false, true].each do |finished|
        after_the_swiss(players: 16, cut: 16, leave: 8)
        cut!
        finish_and_reopen if finished
        delete organizer_tournament_round_path(@t, @t.reload.rounds.max_by(&:number))

        assert_predicate @t.reload, :swiss?
        assert_equal 16, @t.top_cut_size, "finished: #{finished}"
        @t.event_participants.where(dropped: true).find_each { |p| p.update!(dropped: false) }
        cut!
        assert_equal(4, @t.rounds.max_by(&:number).pods.count { |pod| pod.seatings.count == 4 })
      end
    end

    test "a cut a few players short stays as announced, with tables of three" do
      after_the_swiss(players: 16, cut: 16, leave: 2)

      cut!

      assert_equal [3, 3, 4, 4], @t.rounds.max_by(&:number).pods.map { |pod| pod.seatings.count }.sort
      assert_equal 16, @t.top_cut_size
    end

    test "a full cut is untouched, and one with two players left is refused" do
      after_the_swiss(players: 16, cut: 16)
      cut!
      assert_equal [16, [4] * 4], [@t.top_cut_size, @t.rounds.max_by(&:number).pods.map { |pod| pod.seatings.count }]

      after_the_swiss(players: 8, cut: 4, leave: 6)
      cut!
      assert_predicate @t, :swiss?
      assert_equal I18n.t("flash.alert.too_few_for_a_cut"), flash[:alert]
    end

    # --- the champion after the end ---
    test "nobody is dropped from a finished event" do
      after_the_swiss(players: 8, cut: 0)
      patch organizer_tournament_path(@t), params: { tournament: { state: "finished" } }
      champion = @t.event_participants.find_by!(final_position: 1)

      patch drop_organizer_tournament_event_participant_path(@t, champion), params: { reason: "drop" }

      assert_equal I18n.t("flash.alert.event_finished"), flash[:alert]
      assert_not champion.reload.dropped?
      get organizer_tournament_event_participants_path(@t, layout: "application")
      assert_select "[data-row-act=drop], [data-row-act=no_show]", count: 0
    end

    # --- a finalist who left and is then disqualified ---
    test "a finalist who had dropped keeps no place once disqualified, and gets it back with the penalty taken back" do
      after_the_swiss(players: 8, cut: 4)
      cut!
      final = @t.rounds.max_by(&:number).tap { |round| round.update!(published: true, started_at: Time.current) }
      pod = final.pods.sole
      winner, out = pod.event_participants.first(2)
      patch drop_organizer_tournament_event_participant_path(@t, out), params: { reason: "drop" }
      travel 1.minute
      penalty = Infraction.create!(event: @t, player: out.player, pod: pod, kind: "unsporting_conduct",
                                   category: "cheating",
                                   description: "x", penalty: "disqualification")
      post organizer_tournament_round_pod_results_path(@t, final, pod),
           params: { result: { type: "Win", event_participant_id: winner.id } }
      patch organizer_tournament_round_path(@t, final), params: { round: { action: "close" } }

      assert_predicate @t.reload, :finished?
      assert_equal [1, 8], [winner.reload.final_position, out.reload.final_position]

      penalty.destroy!
      assert_equal [true, "drop"], [out.reload.dropped, out.drop_reason]
      assert_operator out.final_position, :<=, 4
    end

    private

    def after_the_swiss(players:, cut:, leave: 0)
      @t = TournamentBuilder.build(players: players, organizer: event_organizers(:standard_organizer))
      @t.update_columns(swiss_rounds_count: 1, top_cut_size: cut) # rubocop:disable Rails/SkipsModelValidations
      @t.rounds.create!(type: SwissRound, number: 1)
      TournamentBuilder.play_round!(@t, winners: (1..(players / 4)).index_with(0))
      @t.event_participants.order(:id).limit(leave).each { |p| Registrations::Drop.call(participant: p, by: nil) }
      @t.reload
    end

    def finish_and_reopen # rubocop:disable Metrics/AbcSize -- each press in order
      final = @t.rounds.max_by(&:number)
      final.update!(published: true, started_at: Time.current)
      winner = final.pods.sole.event_participants.first
      post organizer_tournament_round_pod_results_path(@t, final, final.pods.sole),
           params: { result: { type: "Win", event_participant_id: winner.id } }
      patch organizer_tournament_round_path(@t, final), params: { round: { action: "close" } }
      assert_predicate @t.reload, :finished?
      patch reopen_organizer_tournament_path(@t)
    end

    def cut!
      patch organizer_tournament_path(@t), params: { tournament: { state: "single_elimination" } }
      @t.reload
    end
  end
end
