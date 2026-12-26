# frozen_string_literal: true

require "test_helper"

# A match loss or disqualification taken back: once the round has closed the seat takes what its table says now, in a
# new row, so that every seat keeps a result and no table has two winners.
class InfractionRemovedTest < ActiveSupport::TestCase # rubocop:disable Metrics/ClassLength
  setup { start(players: 4) }

  test "the seat gets the result it had before, in a new row, and the history stays" do
    close(winner: 0)
    penalty = penalise(1)
    assert_results %w[Win Penalty Loss Loss]

    assert_difference -> { rows_of(1).count }, 1 do
      penalty.destroy!
    end

    assert_results %w[Win Loss Loss Loss]
    assert_equal %w[Loss Loss Penalty], rows_of(1).pluck(:type).sort
  end

  test "a disqualification taken back follows the same rule" do
    close(winner: 0)
    penalise(1, :disqualification).destroy!

    assert_results %w[Win Loss Loss Loss]
  end

  test "a table given to another winner after the penalty leaves a loss" do
    close(winner: 0)
    penalty = penalise(1)
    correct("Win", 2)
    penalty.destroy!

    assert_results %w[Loss Loss Win Loss]
  end

  test "a table corrected twice after the penalty, last to a draw, leaves a draw" do
    close(winner: 0)
    penalty = penalise(1)
    correct("Win", 2)
    correct("Draw")
    penalty.destroy!

    assert_results %w[Draw Draw Draw Draw]
  end

  test "a penalised winner gets the win back while nobody else was given the table" do
    close(winner: 0)
    penalise(0).destroy!

    assert_results %w[Win Loss Loss Loss]
  end

  test "a penalised winner whose table went to another player gets a loss, never a second win" do
    close(winner: 0)
    penalty = penalise(0)
    correct("Win", 2)
    penalty.destroy!

    assert_results %w[Loss Loss Win Loss]
  end

  test "the win stays with who was given the table last, also when both are penalised, in any order" do
    [[0, 1], [1, 0]].each do |order|
      start(players: 4)
      close(winner: 0)
      penalties = [penalise(0)]
      correct("Win", 2)
      penalties << penalise(2)
      order.each { |index| penalties[index].destroy! }

      assert_results %w[Loss Loss Win Loss]
    end
  end

  test "given while the round was open and taken back after it closed: the table's loss, draw or win" do
    { 0 => %w[Win Loss Loss Loss], :draw => %w[Draw Draw Draw Draw] }.each do |winner, results|
      start(players: 4)
      penalty = penalise(1)
      correct(*(winner == :draw ? ["Draw"] : ["Win", winner]))
      finish!
      penalty.destroy!

      assert_results results
    end
  end

  test "a winner penalised before the round closed gets the win back after it: every other seat lost" do
    correct("Win", 0)
    penalty = penalise(0)
    finish!
    penalty.destroy!

    assert_results %w[Win Loss Loss Loss]
  end

  test "every seat keeps a result when nothing says who won" do
    penalties = Array.new(4) { |seat| penalise(seat) }
    finish!
    penalties.first.destroy!

    assert_results %w[Loss Penalty Penalty Penalty]
  end

  test "the penalty stays while another match loss or disqualification of the player at the table stands" do
    close(winner: 0)
    first = penalise(1)
    second = penalise(1, :disqualification)
    first.destroy!
    assert_results %w[Win Penalty Loss Loss]

    second.destroy!
    assert_results %w[Win Loss Loss Loss]
  end

  test "another player's match loss, or a warning, does not hold the penalty" do
    close(winner: 0)
    penalise(2)
    penalise(1, :warning)
    penalise(1).destroy!

    assert_results %w[Win Loss Penalty Loss]
  end

  test "in an open round the seat is free again, unless another penalty stands" do
    first = penalise(1)
    second = penalise(1, :disqualification)
    first.destroy!
    assert_equal ["Penalty"], rows_of(1).pluck(:type)

    second.destroy!
    assert_empty rows_of(1)
  end

  test "a round opened again after a correction follows the table too" do
    close(winner: 0)
    penalty = penalise(0)
    correct("Win", 2)
    @round.reload.update!(finished_at: nil)
    penalty.destroy!

    assert_results %w[Loss Loss Win Loss]
  end

  test "a corrected table opened again: the new winner, penalised and closed again or not, gets the win back" do
    [true, false].each do |closed_again|
      start(players: 4)
      close(winner: 0)
      correct("Win", 1)
      @round.reload.update!(finished_at: nil)
      penalty = penalise(1)
      finish! if closed_again
      penalty.destroy!

      assert_results %w[Loss Win Loss Loss]
    end
  end

  test "opened again and given to another player, then both penalised: the win stays with the last one, in any order" do
    [[0, 1], [1, 0]].each do |order|
      start(players: 4)
      correct("Win", 0)
      finish!
      penalties = [penalise(0)]
      @round.reload.update!(finished_at: nil)
      correct("Win", 2)
      finish!
      penalties << penalise(2)
      order.each { |index| penalties[index].destroy! }

      assert_results %w[Loss Loss Win Loss]
    end
  end

  test "a draw replaced before the table was given to a player never comes back next to a loss" do
    correct("Draw")
    finish!
    correct("Win", 1)
    @round.reload.update!(finished_at: nil)
    penalties = [penalise(1), penalise(3)]
    finish!
    penalties.each(&:destroy!)

    assert_equal %w[Loss Loss Loss Win], current.map(&:type).sort
  end

  test "a seat still without a result is not a loss: no win comes from it" do
    close(winner: 2)
    penalty = penalise(1)
    @round.reload.update!(finished_at: nil)
    penalise(2).destroy!
    assert_empty Result.current.where(round: @round, event_participant: seats[2])
    penalty.destroy!

    assert_results ["Loss", "Loss", nil, "Loss"]
  end

  test "a pod of three" do
    start(players: 3)
    close(winner: 0)
    penalty = penalise(0)
    correct("Win", 1)
    penalty.destroy!

    assert_results %w[Loss Win Loss]
  end

  test "1v1: the seat gets the other side of the opponent's score, and its own back when it had won" do
    start(players: 2, format: "one_v_one")
    TournamentBuilder.play_1v1_round!(@event, scores: { 1 => [2, 1] })
    penalise(1).destroy!
    assert_results %w[Win Loss]
    assert_equal [[2, 1, 0], [1, 2, 0]], current.map(&:games)

    penalise(0).destroy!
    assert_results %w[Win Loss]
    assert_equal [[2, 1, 0], [1, 2, 0]], current.map(&:games)

    penalty = penalise(0)
    correct("Win", 1, games: { winner: [2, 0, 0] })
    penalty.destroy!
    assert_results %w[Loss Win]
    assert_equal [[0, 2, 0], [2, 0, 0]], current.map(&:games)
  end

  test "1v1: both players penalised, one before the round closed: the score comes back too" do
    start(players: 2, format: "one_v_one")
    correct("Win", 1, games: { winner: [2, 1, 0] })
    winner = penalise(1)
    finish!
    penalise(0).destroy!
    assert_results %w[Loss Penalty]
    assert_equal [1, 2, 0], current.first.games

    winner.destroy!
    assert_results %w[Loss Win]
    assert_equal [[1, 2, 0], [2, 1, 0]], current.map(&:games)
  end

  test "top cut: out again, through again, or out when another player went through" do
    cut!
    close(winner: 0, wins: Advance, loses: Eliminated)
    penalise(1).destroy!
    assert_results %w[Advance Eliminated Eliminated Eliminated]

    penalise(0).destroy!
    assert_results %w[Advance Eliminated Eliminated Eliminated]

    penalty = penalise(0)
    correct("Win", 2)
    penalty.destroy!
    assert_results %w[Eliminated Eliminated Advance Eliminated]
  end

  test "top cut: given while open and taken back after the round closed" do
    cut!
    penalty = penalise(1)
    correct("Win", 0)
    # The cut has no kept penalty: whoever does not go through is out. Given again after the winner is in, it stands.
    penalty.destroy!
    penalty = penalise(1)
    finish!
    penalty.destroy!

    assert_results %w[Advance Eliminated Eliminated Eliminated]
  end

  test "a league game: the scores go back to what the table says" do
    @event = LeagueBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
    @round = LeagueBuilder.fill_table!(@event, @event.event_participants.order(:created_at).to_a).round
    correct("Win", 0)
    scores = @event.event_participants.order(:id).pluck(:league_score)

    penalty = penalise(0)
    assert_not_equal scores, @event.event_participants.order(:id).pluck(:league_score)
    penalty.destroy!

    assert_results %w[Win Loss Loss Loss]
    assert_equal scores, @event.event_participants.order(:id).pluck(:league_score)
  end

  test "the standings snapshot, the final places and the rankings follow, as with any correction" do
    # A second table that drew: its players pass the penalised winner, so no place is left to a tie.
    start(players: 8)
    Results::Apply.call(pod: Round.find(@round.id).pods.find_by!(number: 2), type: "Draw")
    @event.update_columns(swiss_rounds_count: 1, top_cut_size: 0) # rubocop:disable Rails/SkipsModelValidations
    correct("Win", 0)
    @round.reload.update!(finished_at: Time.current)
    winner = seats.first
    assert_equal 1, winner.reload.final_position
    penalty = penalise(0)
    assert_operator winner.reload.final_position, :>, 4
    assert_operator @event.standings_snapshots.find_by!(event_participant: winner).rank, :>, 4

    assert_difference -> { AuditEvent.where(action: "result_corrected", event: @event).count }, 1 do
      penalty.destroy!
    end

    assert_equal 1, winner.reload.final_position
    assert_equal 1, @event.standings_snapshots.find_by!(event_participant: winner).rank
  end

  private

  def start(players:, format: "multiplayer")
    @event = TournamentBuilder.build(players: players, organizer: event_organizers(:standard_organizer), format: format)
    @round = @event.rounds.create!(type: SwissRound, number: 1)
    @round.update_columns(published: true, started_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
  end

  # The four players again, at a top-cut table.
  def cut!
    close(winner: 0)
    @event.update_columns(swiss_rounds_count: 1, top_cut_size: 4) # rubocop:disable Rails/SkipsModelValidations
    @round = @event.rounds.create!(type: SingleEliminationRound, number: 2)
  end

  def close(winner:, wins: Win, loses: Loss)
    seats.each_with_index do |entry, seat|
      (seat == winner ? wins : loses).create!(round: @round, event_participant: entry)
    end
    finish!
  end

  # Closed without moving the tournament on.
  def finish! = @round.update_columns(finished_at: Time.current) # rubocop:disable Rails/SkipsModelValidations

  def pod = Round.find(@round.id).pods.find_by!(number: 1)

  def seats = pod.seatings.sort_by(&:order).map(&:event_participant)

  def penalise(seat, penalty = :match_loss)
    Infraction.create!(player: seats[seat].player, event: @event, pod: pod, description: "Late", penalty: penalty)
  end

  def correct(type, seat = nil, **)
    Results::Apply.call(pod: pod, type: type, winner: (seats[seat] if seat), **)
  end

  def rows_of(seat) = Result.where(round: @round, event_participant: seats[seat])

  def current
    rows = Result.current.where(round: @round).index_by(&:event_participant_id)
    seats.map { |entry| rows[entry.id] }
  end

  def assert_results(types) = assert_equal(types, current.map { |row| row&.type })
end
