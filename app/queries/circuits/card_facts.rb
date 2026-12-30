# frozen_string_literal: true

module Circuits
  # What a circuit card shows besides its counts (2026-12-17), for a whole list of circuits over the
  # events that list shows: the state from the period (upcoming, running, over), the first of the standings, the next
  # event still to play and the Road to Euro tickets of the circuit's listed qualifiers; for a circuit ending in a
  # final (2026-12-17) the final when listed and its winner once played. Four queries for the list, two more only when
  # a circuit has a final, never one per card.
  class CardFacts
    Fact = Data.define(:state, :leader, :next_event, :road_tickets, :final_event, :champion)
    NONE = Fact.new(state: nil, leader: nil, next_event: nil, road_tickets: 0, final_event: nil, champion: nil)
    NO_FINAL = { final_event: nil, champion: nil }.freeze

    # { circuit id => Fact } for every circuit given.
    def self.for(circuits, events, today: Time.zone.today) = new(circuits, events, today).facts

    # { circuit id => its next event still to play }, that alone.
    def self.next_events(circuits, events, today: Time.zone.today)
      circuits.any? ? new(circuits, events, today).next_events : {}
    end

    # { circuit id => what a card says comes next }: its next event or, with none left, the final still to play.
    def self.to_play(circuits, events, today: Time.zone.today)
      circuits.any? ? new(circuits, events, today).to_play : {}
    end

    def initialize(circuits, events, today)
      @circuits = circuits.to_a
      @ids = @circuits.map(&:id)
      @listed = events
      @events = events.where(circuit_id: @ids)
      @today = today
    end

    def facts
      lists = { periods: event_periods, leaders: first_of_standings, upcoming: next_events, tickets: road_tickets,
                finals: final_facts }
      @circuits.to_h { |circuit| [circuit.id, fact(circuit, lists)] }
    end

    # The soonest event from today on that is not finished; one whose date is to be announced has no real date.
    def next_events
      @events.where(start_time: @today.beginning_of_day..).where(date_tba: false)
        .where.not(state: Tournament.states.fetch("finished"))
        .select("DISTINCT ON (events.circuit_id) events.*").order(:circuit_id, :start_time, :id)
        .index_by(&:circuit_id)
    end

    def to_play
      finals = final_facts.transform_values { |fact| fact[:final_event] }.reject { |_, final| final.over? }
      finals.merge(next_events)
    end

    private

    # The circuit's own dates when both are set (as Circuit#period), else its events' first start and last end.
    def state(circuit, events_period)
      first, last = circuit.starts_on && circuit.ends_on ? [circuit.starts_on, circuit.ends_on] : events_period
      return unless first && last
      return "upcoming" if @today < first.to_date
      return "over" if @today > last.to_date

      "running"
    end

    def event_periods
      last_day = Arel.sql("MAX(COALESCE(events.end_time, events.start_time))")
      @events.where.not(start_time: nil).group(:circuit_id)
        .pluck(:circuit_id, Arel.sql("MIN(events.start_time)"), last_day)
        .to_h { |id, first, last| [id, [first, last]] }
    end

    # The first of each circuit's standings in CircuitStanding.ranked's order, only with points.
    def first_of_standings
      CircuitStanding.where(circuit_id: @ids).where("circuit_standings.points > 0")
        .select("DISTINCT ON (circuit_standings.circuit_id) circuit_standings.*")
        .order(:circuit_id).order(*CircuitStanding.ranked.order_values)
        .preload(player: :user).index_by(&:circuit_id)
    end

    def fact(circuit, lists)
      Fact.new(state: state(circuit, lists[:periods][circuit.id]), leader: lists[:leaders][circuit.id],
               next_event: lists[:upcoming][circuit.id], road_tickets: lists[:tickets].fetch(circuit.id, 0),
               **lists[:finals].fetch(circuit.id, NO_FINAL))
    end

    # { circuit id => its final and champion } for the circuits ending in a final whose final is listed (a draft or
    # canceled one is not). A final is seldom in a circuit itself, so a list's own condition on circuit_id (/circuits
    # keeps only events in one) does not apply. No query when no circuit has a final.
    def final_facts
      wanted = @circuits.select { |circuit| circuit.final? && circuit.final_event_id }
      return {} if wanted.empty?

      finals = listed_finals(wanted)
      winners = champions(finals.values)
      wanted.to_h { |circuit| [circuit.id, finals[circuit.final_event_id]] }.compact
        .transform_values { |final| { final_event: final, champion: winners[final.id] } }
    end

    def listed_finals(circuits)
      @listed.unscope(where: :circuit_id).where(id: circuits.map(&:final_event_id)).index_by(&:id)
    end

    # Each played final's winner (Circuit#final_champion), with the name.
    def champions(finals)
      played = finals.select(&:finished?).map(&:id)
      return {} if played.empty?

      EventParticipant.where(event_id: played, final_position: 1).order(:id).preload(player: :user)
        .group_by(&:event_id).transform_values(&:first)
    end

    def road_tickets
      return {} unless Features.on?(:road)

      Road::Due.qualifiers.where(id: @events.select(:id)).group(:circuit_id).sum(:road_ticket_count)
    end
  end
end
