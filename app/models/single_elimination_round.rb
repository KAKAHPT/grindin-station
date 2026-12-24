# frozen_string_literal: true

class SingleEliminationRound < Round
  # As SwissRound. Only when it is made: a round of an event that has two with one number can still be closed or undone.
  validates :number, uniqueness: { scope: :event_id }, on: :create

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
end
