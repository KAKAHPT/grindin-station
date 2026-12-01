# frozen_string_literal: true

# Finished tournaments for the circuit points tests: final positions 1..N in participant order, an optional cut
# (one cut round seating the cut, then a final table of the top 4: one Advance, or nobody advancing).
module CircuitEventHelper
  # rubocop:disable-next Metrics/ParameterLists -- test builder, every argument has a default
  def finished_event(players:, cut:, final: :win, unplaced: 0, format: "multiplayer", circuit: nil)
    event = TournamentBuilder.build(players: players, organizer: event_organizers(:standard_organizer),
                                    state: :finished, format: format)
    participants = event.event_participants.order(:created_at, :id).to_a
    participants.each_with_index do |participant, index|
      position = index < players - unplaced ? index + 1 : nil
      participant.update_column(:final_position, position) # rubocop:disable Rails/SkipsModelValidations
    end
    seat_cut(event, participants.first(cut), final) if cut.positive?
    event.update_column(:circuit_id, circuit.id) if circuit # rubocop:disable Rails/SkipsModelValidations
    event.reload
  end

  def player_at(event, position) = event.event_participants.find_by!(final_position: position).player_id

  # Points in finishing order.
  def places(event, points)
    event.event_participants.where.not(final_position: nil).order(:final_position).map { |p| points[p.player_id] }
  end

  private

  def seat_cut(event, cut, final)
    first = cut_round(event, 50)
    cut.each_slice(4).with_index(1) { |group, number| seat(first, number, group) }
    last = cut_round(event, 51)
    finalists = cut.first(event.one_v_one? ? 2 : 4)
    seat(last, 1, finalists)
    finalists.each_with_index do |participant, index|
      final_result(final, index).create!(round: last, event_participant: participant)
    end
  end

  # As the app records a cut table: the winner advances, the others are eliminated; :draw = no winner at all.
  def final_result(final, index)
    return Eliminated if final == :draw

    index.zero? ? Advance : Eliminated
  end

  def cut_round(event, number)
    SingleEliminationRound.insert({ event_id: event.id, number: number, created_at: Time.current, # rubocop:disable Rails/SkipsModelValidations
                                    updated_at: Time.current })
    event.rounds.find_by!(number: number)
  end

  def seat(round, number, participants)
    pod = round.pods.create!(number: number, size: participants.size)
    participants.each_with_index do |participant, index|
      pod.seatings.create!(event_participant: participant, order: index + 1, assigned_by: "ranked")
    end
  end
end
