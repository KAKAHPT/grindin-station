# frozen_string_literal: true

module Euro
  module Tickets
    # The Final TO gives a country its tickets. Refused (Euro::Refused) past the Final's seats (:over_seats, with
    # the most it can be) or below what the country already shared or spent (:below_committed, with that number).
    class SetPool
      def self.call(by:, country:, tickets:)
        raise Refused, :not_allowed unless by.final?

        tickets = Amount.read(tickets)
        country = country.to_s.strip.upcase
        raise Refused, :bad_country unless I18n.exists?("profiles.countries.#{country}", :en)

        Championship.current.with_lock { write(by, country, tickets) }
      end

      def self.write(by, country, tickets)
        ledger = Ledger.new
        was = ledger.pool(country)
        most = ledger.free + was
        raise Refused.new(:over_seats, most) if tickets > most
        raise Refused.new(:below_committed, ledger.committed(country)) if tickets < ledger.committed(country)

        pool = CountryPool.find_or_initialize_by(country: country)
        pool.update!(tickets: tickets)
        Audit.record("euro_pool_set", actor: by.user, subject: pool, country: country, from: was, to: tickets)
        tell(pool, was)
        pool
      end

      def self.tell(pool, was)
        return if pool.tickets == was

        holders = Role.active.country_tos.where(country: pool.country).pluck(:user_id)
        Notify.create_for(holders, kind: "euro_pool_set", subject: pool)
      end
      private_class_method :write, :tell
    end
  end
end
