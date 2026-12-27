# frozen_string_literal: true

# A tournament of 16 played to its end: one swiss round (pod 1 seat 1 wins, pod 2 seat 2 wins, pod 3 draws, pod 4 seat 4
# wins) and a top 4 whose first seat wins.
module FinishedTournament
  def finished_tournament(cut: 4, **attributes)
    t = TournamentBuilder.build(players: 16, organizer: event_organizers(:standard_organizer))
    t.update_columns(swiss_rounds_count: 1, top_cut_size: cut) # rubocop:disable Rails/SkipsModelValidations
    t.rounds.create!(type: SwissRound, number: 1)
    TournamentBuilder.play_round!(t, winners: { 1 => 0, 2 => 1, 3 => :draw, 4 => 3 })
    play_final(t.reload) if cut.positive?
    t.update_columns(state: Tournament.states["finished"], **attributes) # rubocop:disable Rails/SkipsModelValidations
    Tournaments::FinishTournamentJob.perform_now(t.reload)
    t.reload
  end

  private

  def play_final(tournament)
    tournament.update_columns(state: Tournament.states["single_elimination"]) # rubocop:disable Rails/SkipsModelValidations
    final = tournament.rounds.create!(type: SingleEliminationRound, number: 2)
    final.pods.first.seatings.each_with_index do |seating, i|
      (i.zero? ? Advance : Eliminated).create!(round: final, event_participant: seating.event_participant)
    end
    final.update_columns(published: true, finished_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
  end
end
