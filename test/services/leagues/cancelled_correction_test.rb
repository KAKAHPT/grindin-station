# frozen_string_literal: true

require "test_helper"

module Leagues
  # A table cancelled while a correction of its still unconfirmed result was waiting (issue #266): the request
  # ends with the game, and the league can close.
  class CancelledCorrectionTest < ActiveSupport::TestCase
    setup do
      @organizer = event_organizers(:standard_organizer)
      @league = LeagueBuilder.build(players: 8, organizer: @organizer)
      @league.update!(result_confirmation: "one")
      @players = @league.event_participants.order(:created_at).to_a
      @pod = LeagueBuilder.fill_table!(@league, @players.first(4))
      @table = @pod.league_table
      Results::Report.call(pod: @pod, participant: @players[0], type: "Win", winner: @players[0])
      Tables::RequestCorrection.call(table: @table, participant: @players[1], reason: "Ganhei eu")
    end

    test "the organizer's own cancellation ends the waiting correction, and the league closes" do
      Tables::DecideCancel.void(table: @table.reload, by: @organizer.user, reason: "Ninguém jogou")

      @table.reload
      assert_equal %w[cancelled void], [@table.state, @table.correction_state]
      assert_equal @organizer.user, @table.correction_decided_by
      assert_not_nil @table.correction_decided_at
      assert_equal "Ganhei eu", @table.correction_reason

      Lifecycle.close(@league.reload, by: @organizer.user)
      assert_predicate @league.reload, :closed?
    end

    test "an approved cancellation request ends the waiting correction too, and the scores are untouched" do
      scores = @league.event_participants.order(:id).pluck(:league_score)
      Tables::RequestCancel.call(table: @table.reload, participant: @players[2], reason: "Não houve jogo")
      Lifecycle.close(@league.reload, by: @organizer.user)
      assert_predicate @league.reload, :closing?

      Tables::DecideCancel.call(table: @table.reload, by: @organizer.user, approve: true)

      assert_equal "void", @table.reload.correction_state
      assert_predicate @league.reload, :closed?
      assert_equal scores, @league.event_participants.order(:id).pluck(:league_score)
    end

    test "a refused cancellation leaves the correction waiting, to be answered as usual" do
      Tables::RequestCancel.call(table: @table.reload, participant: @players[2], reason: "Não houve jogo")
      Tables::DecideCancel.call(table: @table.reload, by: @organizer.user, approve: false)

      assert_predicate @table.reload, :correction_pending?
      Tables::ResolveCorrection.call(table: @table, by: @organizer.user, result: "keep")
      assert_equal "kept", @table.reload.correction_state
    end

    # Leagues caught by the bug before the fix: the table is cancelled, its correction still reads pending.
    test "a correction left pending on a cancelled table does not hold the league and is refused cleanly" do
      Tables::DecideCancel.void(table: @table.reload, by: @organizer.user, reason: "Ninguém jogou")
      @table.update_columns(correction_state: "pending") # rubocop:disable Rails/SkipsModelValidations

      assert_not @league.league_tables.correction_pending.exists?
      Lifecycle.close(@league.reload, by: @organizer.user)
      assert_predicate @league.reload, :closed?
      error =
        assert_raises(Tables::NotAllowed) do
          Tables::ResolveCorrection.call(table: @table.reload, by: @organizer.user, result: "keep")
        end
      assert_equal "nothing_pending", error.message
    end
  end
end
