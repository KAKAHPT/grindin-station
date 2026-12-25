# frozen_string_literal: true

class SingleEliminationRound < Round
  # As SwissRound. Only when it is made: a round of an event that has two with one number can still be closed or undone.
  validates :number, uniqueness: { scope: :event_id }, on: :create

  # A cut table left without a winner (disqualified after the result) while somebody else there could be it holds the
  # round open too.
  def blocking_pods
    (super | pods.preload(:seatings, round: :results).select { |pod| winnerless?(pod) }).sort_by(&:number)
  end

  # And a winner: without one nobody goes on, or the event ends with no champion.
  def settled? = super && blocking_pods.none? { |pod| winnerless?(pod) }

  def display_name
    event.single_elimination_round_name(number)
  end

  def create_pods
    Tournaments::CreateSingleEliminationPodsJob.perform_now(self)
  end

  def last_single_elimination_round?
    number == (
      event.number_of_swiss_rounds + event.number_of_single_elimination_rounds
    )
  end

  def duration
    last_single_elimination_round? ? nil : event.top_cut_round_minutes.minutes
  end

  # Closing the final finishes the tournament (final positions, circuit points, rankings).
  def advance_tournament!
    return event.update!(state: :finished) if last_single_elimination_round?

    Tournaments::StartSingleEliminationRoundJob.perform_now(event)
  end

  def winnerless?(pod) = pod.current_results.any?(Eliminated) && pod.current_results.none?(Advance)
end
