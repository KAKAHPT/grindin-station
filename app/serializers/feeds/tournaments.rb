# frozen_string_literal: true

module Feeds
  # Finished multiplayer tournaments whole, for who has a key: [{id, name, url, starts_at, updated, topCut, standings:
  # [{rank, player, name, commander, decklist, wins, losses, draws}], rounds: [{round, stage ("swiss" or "cut"), byes,
  # pods: [{table, seats: [{seat, player}], result ("Win", "Draw" or "None"), winner}]}]}]. player, byes and winner are
  # PlayerIds; topCut is how many players the cut had, 0 without one; wins, losses and draws are the swiss rounds'. The
  # commander always (the Metagame tab shows it), partners in name order; decklist is a link, only of who shows theirs
  # after an event, never the cards.
  class Tournaments
    # events: a relation with each row's last_change (LAST_CHANGE).
    def self.call(events, base_url:)
      events.preload(event_participants: [:event, { player: :user }, { results: :round }],
                     rounds: [:results, { pods: :seatings }])
        .map { |event| new(event, base_url).to_h }
    end

    def initialize(event, base_url)
      @event = event
      @base_url = base_url
      @ids = event.event_participants.to_h { |participant| [participant.id, PlayerIds.of(participant)] }
      @rounds = event.rounds.select { |round| round.published? && round.past? }.sort_by(&:number)
    end

    def to_h
      { id: @event.id, name: @event.name, url: "#{@base_url}/t/#{@event.slug}",
        starts_at: (Feeds.iso(@event.start_time) unless @event.date_tba), updated: Feeds.iso(@event.last_change),
        topCut: top_cut, standings: standings, rounds: @rounds.map { |round| round(round) } }
    end

    private

    def top_cut
      first = @rounds.find { |round| cut?(round) }
      first ? first.pods.sum { |pod| pod.seatings.size } + Feeds.byes(first).size : 0
    end

    def cut?(round) = round.is_a?(SingleEliminationRound)

    def standings
      @event.event_participants.select(&:final_position).sort_by(&:final_position).map { |entry| standing(entry) }
    end

    def standing(entry)
      { rank: entry.final_position, player: @ids[entry.id], name: entry.name,
        commander: commander(entry), decklist: decklist(entry),
        wins: entry.number_of_wins, losses: entry.number_of_losses, draws: entry.number_of_draws }
    end

    def commander(entry) = entry.commander_text.to_s.split(%r{\s+/\s+}).sort.join(" / ").presence

    # The player's own word, also at the older events where the organizer's switch shows the lists on the site.
    def decklist(entry)
      entry.decklist_url if entry.decklist_public? && entry.player.user.share_decklists?
    end

    def round(round)
      { round: Feeds.round_label(round), stage: cut?(round) ? "cut" : "swiss",
        byes: @ids.values_at(*Feeds.byes(round)), pods: pods(round) }
    end

    def pods(round)
      results = round.results.index_by(&:event_participant_id)
      round.pods.select { |pod| pod.seatings.any? }.sort_by(&:number).map { |pod| pod(pod, results) }
    end

    def pod(pod, results)
      here = pod.seatings.filter_map { |seating| results[seating.event_participant_id] }
      won = here.find { |result| result.is_a?(Win) || result.is_a?(Advance) }
      { table: pod.number, seats: pod.seatings.sort_by(&:order).map { |seating| seat(seating) },
        result: outcome(won, here), winner: won && @ids[won.event_participant_id] }
    end

    def seat(seating) = { seat: seating.order, player: @ids[seating.event_participant_id] }

    # None: nobody has the win and it was no draw, for example when the winner was penalised afterwards.
    def outcome(won, results)
      if won then "Win"
      elsif results.any?(Draw) then "Draw"
      else "None"
      end
    end
  end
end
