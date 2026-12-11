# frozen_string_literal: true

# 8-player tournaments with commanders, given in the order of the final standings (finished unless told
# otherwise), for the site's Metagame page tests.
module MetagameWorld
  # The fixtures' own finished tournaments are set aside so only the ones built here count.
  def clear_finished_tournaments
    Tournament.where(state: :finished).update_all(state: Tournament.states[:canceled]) # rubocop:disable Rails/SkipsModelValidations
  end

  def finished_tournament(at:, country:, name:, commanders:, state: :finished)
    event = TournamentBuilder.build(players: commanders.size, organizer: event_organizers(:standard_organizer))
    event.update_columns(swiss_rounds_count: 1, top_cut_size: 0, start_time: at, end_time: at + 8.hours, # rubocop:disable Rails/SkipsModelValidations
                         country: country, name: name)
    play_one_round(event)
    # In the order of the final standings: the first commander is always the winner's.
    event.event_participants.order(:final_position).zip(commanders) do |entry, commander|
      entry.update_columns(commander: commander) # rubocop:disable Rails/SkipsModelValidations
    end
    event.update_column(:state, state) # rubocop:disable Rails/SkipsModelValidations
    event
  end

  private

  def play_one_round(event)
    event.rounds.create!(type: SwissRound, number: 1)
    TournamentBuilder.play_round!(event, winners: { 1 => 0, 2 => 0 })
    entries = Feeds::Standings.ranked(event, EventParticipant.standings_for(event))
    entries.each_with_index { |entry, i| entry.update_columns(final_position: i + 1) } # rubocop:disable Rails/SkipsModelValidations
  end
end
