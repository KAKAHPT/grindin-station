# frozen_string_literal: true

module Euro
  module TicketRequests
    # Whoever holds a request gives the tickets, all or fewer than asked. A country TO takes them from the
    # country's free tickets and raises the regional TO's share and the event together. The Final TO takes them
    # from the Final's free seats and raises the country's tickets, the share (if any) and the event in one step.
    class Grant < Step
      FROM = Climbing::OPEN
      KIND = "granted"
      NOTICE = "euro_tickets_granted"

      private

      def allowed? = holder?

      def apply
        amount = granted
        request.with_final? ? from_the_seats(amount) : from_the_country(amount)
        raise_tickets(amount)
        move("granted", amount: amount, decided_by: by.user)
      end

      def granted
        amount = @amount.present? ? Tickets::Amount.read(@amount, least: 1) : request.amount
        raise Refused.new(:over_asked, request.amount_asked) if amount > request.amount_asked

        amount
      end

      def from_the_country(amount)
        missing = amount - Ledger.new.pool_free(entry.country)
        raise Refused.new(:no_room, missing) if missing.positive?
      end

      def from_the_seats(amount)
        free = Ledger.new.free
        raise Refused.new(:no_seats, free) if amount > free

        pool = CountryPool.find_or_initialize_by(country: entry.country)
        pool.update!(tickets: pool.tickets.to_i + amount)
      end

      def raise_tickets(amount)
        role = request.role
        role.update!(tickets: role.tickets + amount) if role.regional_to?
        entry.update!(tickets: entry.tickets + amount)
      end
    end
  end
end
