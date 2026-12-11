# frozen_string_literal: true

module Euro
  # The championship's ticket sums. One number rules everything, the Final's seats: the country pools fit in the
  # seats, a country's regional shares and its country TO's own events fit in its pool, and a regional TO's events
  # fit in their share. Writers call it inside `Championship#with_lock`.
  class Ledger
    def initialize(championship = Championship.current)
      @championship = championship
    end

    delegate :seats, to: :@championship

    def pools = @pools ||= CountryPool.pluck(:country, :tickets).to_h
    def pooled = pools.values.sum
    def free = seats - pooled
    def pool(country) = pools.fetch(country, 0)
    # A number of tickets as a part of the season's total, in percent; 0 while there is no total.
    def part(tickets) = seats.positive? ? tickets * 100.0 / seats : 0.0
    # The countries that hold tickets, the largest first: [["ES", 50], …].
    def chart = pools.select { |_, tickets| tickets.positive? }.sort_by { |country, tickets| [-tickets, country] }

    # What a country's pool already owes: its regional TOs' shares and the country TO's own accepted events.
    def committed(country)
      shares.fetch(country, 0) + held.sum do |entry|
        entry.role.country_to? && entry.country == country ? event_tickets(entry) : 0
      end
    end

    def pool_free(country) = pool(country) - committed(country)

    # Tickets of a TO's accepted events.
    def used(role) = held.sum { |entry| entry.role_id == role.id ? event_tickets(entry) : 0 }

    # What an event takes from its organizer: all its tickets, or only those already given once it is canceled.
    def event_tickets(entry) = entry.tournament_gone? ? [given(entry), entry.tickets].min : entry.tickets

    # Tickets of an event already given to players (waiting for approval or approved).
    def given(entry) = (@given ||= Ticket.live.group(:euro_event_id).count).fetch(entry.id, 0)

    # What a TO can still put on events: a regional TO the rest of their share, a country TO the rest of the pool.
    def room(role)
      return role.tickets - used(role) if role.regional_to?

      role.country_to? ? pool_free(role.country) : 0
    end

    def room_for?(role, tickets) = tickets <= room(role)

    private

    # A regional TO's share while they hold the role; once removed, only what their accepted events still hold.
    def shares
      @shares ||=
        Role.regional_tos.to_a.each_with_object(Hash.new(0)) do |role, sums|
          sums[role.country] += role.active? ? role.tickets : used(role)
        end
    end

    def held = @held ||= Event.accepted.includes(:event, :role).to_a
  end
end
