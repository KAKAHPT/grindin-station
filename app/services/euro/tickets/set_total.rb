# frozen_string_literal: true

module Euro
  module Tickets
    # The season's total of tickets, which is the Final's seats. For whoever may change the seats. Refused
    # (Euro::Refused) below what the countries already have (:below_pools, with that number).
    class SetTotal
      def self.call(by:, tickets:)
        raise Refused, :not_allowed unless by.can?(:change_seats)

        number = Amount.read(tickets)
        Championship.current.with_lock { write(by, number) }
      end

      def self.write(by, number)
        championship = Championship.current
        pooled = CountryPool.sum(:tickets)
        raise Refused.new(:below_pools, pooled) if number < pooled

        was = championship.seats
        championship.update!(seats: number)
        Audit.record("euro_page_changed", actor: by.user, subject: championship, changed: ["seats"], from: was,
                                          to: number)
        championship
      end
      private_class_method :write
    end
  end
end
