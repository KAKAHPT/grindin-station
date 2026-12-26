# frozen_string_literal: true

require "test_helper"

module Results
  # A match loss or disqualification stays until a judge takes it back, whoever enters the table's result and in
  # whatever order (live tests, 2026-12-26).
  class PenaltyStandsTest < ActiveSupport::TestCase # rubocop:disable Metrics/ClassLength
    setup do
      @t = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
      @t.update_columns(swiss_rounds_count: 2, top_cut_size: 4) # rubocop:disable Rails/SkipsModelValidations
      @round = @t.rounds.create!(type: SwissRound, number: 1)
      @round.update!(published: true, started_at: Time.current)
      @pod = @round.pods.first
      @ana, @rui, *@others = @pod.event_participants.to_a
    end

    test "the staff cannot give the win to a player with a match loss at that table" do
      penalise(@ana)

      error = assert_raises(NotAllowed) { win(@ana) }

      assert_equal "penalty_stands", error.message
      assert_equal %w[Penalty], types.compact
    end

    test "nor the cut table to a disqualified one" do
      TournamentBuilder.play_round!(@t, winners: { 1 => 0, 2 => 0 })
      cut = @t.rounds.create!(type: SingleEliminationRound, number: 3)
      pod = cut.pods.first
      player = pod.event_participants.first
      Penalty.create!(round: cut, event_participant: player)

      assert_raises(NotAllowed) { Apply.call(pod: pod, type: "Win", winner: player) }
    end

    test "the penalty taken back, the win can be given" do
      penalise(@ana).destroy!

      win(@ana)

      assert_equal %w[Win Loss Loss Loss], types
    end

    test "a match loss given from the roster goes to the table the player is at" do
      infraction = penalise(@ana, pod: nil)

      assert_equal @pod, infraction.pod
      assert @pod.reload.penalised?(@ana)
    end

    test "with no table being played it is refused, not kept without effect" do
      TournamentBuilder.play_round!(@t, winners: { 1 => 0, 2 => 0 })

      infraction = build(@ana, pod: nil)

      assert_not infraction.save
      assert_includes infraction.errors.details[:base], { error: :no_table_for_penalty }
      assert build(@ana, pod: nil, penalty: :warning).save
      assert build(@ana, pod: nil, penalty: :disqualification).save
    end

    test "the same match loss by a second judge is refused" do
      penalise(@ana)
      second = build(@ana)

      assert_not second.save
      assert_includes second.errors.details[:base], { error: :already_penalised }
      assert_equal 1, Infraction.where(pod: @pod, penalty: :match_loss).count
      assert build(@ana, penalty: :disqualification).save, "a disqualification after a match loss is another thing"
    end

    test "taken back at a table somebody won, the player lost there as the others: nobody can report it again" do
      win(@rui)
      penalty = penalise(@ana)

      penalty.destroy!

      assert_equal %w[Loss Win Loss Loss], types
      assert_predicate @pod.reload, :finished?
    end

    test "taken back from the player who had won, the win returns" do
      win(@ana)
      penalise(@ana).destroy!

      assert_equal %w[Win Loss Loss Loss], types
    end

    test "taken back at a drawn table, the draw returns" do
      Apply.call(pod: @pod, type: "Draw")
      penalise(@ana).destroy!

      assert_equal %w[Draw Draw Draw Draw], types
    end

    test "taken back before the table has a result, the seat is free" do
      penalise(@ana).destroy!

      assert_equal [nil] * 4, types
    end

    test "a win waiting for confirmation falls when its player gets a match loss" do
      @t.update_columns(result_confirmation: "one") # rubocop:disable Rails/SkipsModelValidations
      Report.call(pod: @pod, participant: @ana, type: "Win", winner: @ana)

      penalise(@ana)

      assert_nil @pod.reload.pending_result
      assert_empty @pod.confirmations
    end

    test "a report naming another winner goes on waiting" do
      @t.update_columns(result_confirmation: "one") # rubocop:disable Rails/SkipsModelValidations
      Report.call(pod: @pod, participant: @rui, type: "Win", winner: @rui)

      penalise(@ana)

      assert_equal @rui.id, @pod.reload.pending_result["winner_id"]
    end

    test "a league never accepts by itself the win of a player with a match loss" do
      league = LeagueBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                   result_confirmation: "one")
      pod = LeagueBuilder.fill_table!(league, league.event_participants.to_a)
      winner = pod.event_participants.first
      pod.update!(pending_result: { "type" => "Win", "winner_id" => winner.id }, reported_at: 2.days.ago)
      Penalty.create!(round: pod.round, event_participant: winner)

      ::Leagues::AcceptPendingJob.perform_now

      assert_equal %w[Penalty], pod.reload.results.map(&:type)
      assert_nil pod.pending_result
    end

    private

    def build(participant, pod: @pod, penalty: :match_loss)
      Infraction.new(player: participant.player, event: @t, pod: pod, penalty: penalty, description: "x")
    end

    def penalise(participant, **) = build(participant, **).tap(&:save!)
    def win(participant) = Apply.call(pod: @pod.reload, type: "Win", winner: participant)

    def types
      rows = Result.current.where(round: @round).index_by(&:event_participant_id)
      [@ana, @rui, *@others].map { |participant| rows[participant.id]&.type }
    end
  end
end
