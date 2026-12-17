# frozen_string_literal: true

module Circuits
  # What a circuit card shows besides its counts (owner's option B, 2026-12-17), for a whole list of circuits over the
  # events that list shows: the state from the period (upcoming, running, over), the first of the standings, the next
  # event still to play and the Road to Euro tickets of the circuit's listed qualifiers. Four queries for the list,
  # never one per card.
  class CardFacts
    Fact = Data.define(:state, :leader, :next_event, :road_tickets)
    NONE = Fact.new(state: nil, leader: nil, next_event: nil, road_tickets: 0)

    # { circuit id => Fact } for every circuit given.
    def self.for(circuits, events, today: Time.zone.today) = new(circuits, events, today).facts

    def initialize(circuits, events, today)
      @circuits = circuits.to_a
      @ids = @circuits.map(&:id)
      @events = events.where(circuit_id: @ids)
      @today = today
    end

    def facts
      periods = event_periods
      leaders = first_of_standings
      upcoming = next_events
      tickets = road_tickets
      @circuits.to_h do |circuit|
        [circuit.id, Fact.new(state: state(circuit, periods[circuit.id]), leader: leaders[circuit.id],
                              next_event: upcoming[circuit.id], road_tickets: tickets.fetch(circuit.id, 0))]
      end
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

    # The soonest event from today on that is not finished; one whose date is to be announced has no real date.
    def next_events
      @events.where(start_time: @today.beginning_of_day..).where(date_tba: false)
        .where.not(state: Tournament.states.fetch("finished"))
        .select("DISTINCT ON (events.circuit_id) events.*").order(:circuit_id, :start_time, :id)
        .index_by(&:circuit_id)
    end

    def road_tickets
      return {} unless Features.on?(:road)

      Road::Due.qualifiers.where(circuit_id: @ids).group(:circuit_id).sum(:road_ticket_count)
    end
  end
end
