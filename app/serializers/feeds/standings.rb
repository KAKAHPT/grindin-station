# frozen_string_literal: true

module Feeds
  # {tid, name, updated (epoch seconds), standings: [{rank, name, id, commander, wins, losses, draws, points, winRate,
  # seats, movement}]}; movement is places moved up since the last swiss round (negative = down; null before
  # round 2 closes and once the swiss is over). 1v1 rows have omw, gw, ogw (4 decimals) instead of seats.
  # id is the player's UUID: opaque and stable. Not player.key, which is MD5(e-mail + name): fast to
  # brute-force from a public name, changes on every rename, and survives account removal. For a key (profiles:, see
  # PublicProfiles) the row has profile instead of id.
  class Standings
    def self.call(event, updated: Feeds.last_change(event), profiles: nil) = new(event, profiles).to_h(updated)

    # Ranked participants (see EventParticipant#ranked?) in the order of the public standings page: final
    # positions once the event is finished, then playing before dropped (a player who reached the cut never counts as
    # dropped here), then rank score, then name.
    def self.ranked(event, participants = EventParticipant.standings_for(event))
      final = event.finished?
      participants.select(&:ranked?).sort_by do |p|
        [final && p.final_position ? 0 : 1, (p.final_position if final).to_i, p.left_the_ranking? ? 1 : 0,
         -p.rank_score, p.name]
      end
    end

    def initialize(event, profiles = nil)
      @event = event
      @profiles = profiles
    end

    # An event that hides its standings until the end (M14) lists nobody until it is finished.
    def to_h(updated)
      rows = @event.standings_hidden? ? [] : self.class.ranked(@event).each.with_index(1).map { |p, rank| row(p, rank) }
      { tid: @event.slug, name: @event.name, updated: Feeds.epoch(updated), standings: rows }
    end

    private

    def row(participant, rank)
      { rank: rank, name: participant.name, **who(participant),
        commander: Feeds.commander(@event, participant),
        wins: participant.number_of_wins, losses: participant.number_of_losses, draws: participant.number_of_draws,
        points: participant.match_points, winRate: participant.win_rate&.round(4),
        movement: participant.movement_since_last_round }.merge(tiebreakers(participant))
    end

    def who(participant)
      @profiles ? { profile: @profiles.of(participant.player.user) } : { id: participant.player_id }
    end

    def tiebreakers(participant)
      return { seats: seats(participant.seat_counts) } unless @event.one_v_one?

      { omw: participant.opponents_match_win_rate.round(4), gw: participant.game_win_rate.round(4),
        ogw: participant.opponents_game_win_rate.round(4) }
    end

    # Seats 1-4 always; seat 5 only for someone who sat there (5-player pods).
    def seats(counts)
      seats = (1..4).to_h { |position| [position.to_s, counts[position]] }
      counts[5].positive? ? seats.merge("5" => counts[5]) : seats
    end
  end
end
