# frozen_string_literal: true

# The phone Menu bar's chip for the player looking at a tournament (shared/_viewer_chip, owner 2026-12-12).
module ViewerChipHelper
  STARTED = %w[swiss single_elimination finished].freeze

  # The chip's locals for a tournament the viewer plays in, once it has started; nil otherwise. The place is the
  # final position once finished, else the place after the latest closed swiss round (nil before the first closes,
  # and while the organizer hides the standings).
  def tournament_viewer_chip(event, participant)
    return unless event.is_a?(Tournament) && participant&.ranked? && STARTED.include?(event.state)

    { user: participant.player&.user, name: participant.name, rank: tournament_viewer_rank(event, participant),
      wins: participant.number_of_wins, losses: participant.number_of_losses, draws: participant.number_of_draws }
  end

  private

  def tournament_viewer_rank(event, participant)
    return if event.standings_hidden?
    return participant.final_position if event.finished?

    StandingsSnapshot.where(event_participant_id: participant.id).order(round_number: :desc).pick(:rank)
  end
end
