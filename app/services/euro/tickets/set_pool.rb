# frozen_string_literal: true

module Euro
  module Tickets
    # The Final TO gives a country its tickets. Refused (Euro::Refused) past the Final's seats (:over_seats, with
    # the most it can be) or below what the country already shared or spent (:below_committed, with that number).
    # With `add`, that many more on top of what the country has (read inside the lock).
    class SetPool
      def self.call(by:, country:, tickets: nil, add: nil)
        raise Refused, :not_allowed unless by.final?

        number = add.nil? ? Amount.read(tickets) : Amount.read(add, least: 1)
        country = country.to_s.strip.upcase
        raise Refused, :bad_country unless I18n.exists?("profiles.countries.#{country}", :en)

        Championship.current.with_lock { write(by, country, number, more: !add.nil?) }
      end

      def self.write(by, country, tickets, more: false)
        ledger = Ledger.new
        was = ledger.pool(country)
        tickets += was if more
        fits!(ledger, country, tickets, was)
        pool = CountryPool.find_or_initialize_by(country: country)
        pool.update!(tickets: tickets)
        Audit.record("euro_pool_set", actor: by.user, subject: pool, country: country, from: was, to: tickets)
        tell(pool, was)
        pool
      end

      def self.fits!(ledger, country, tickets, was)
        most = ledger.free + was
        raise Refused.new(:over_seats, most) if tickets > most
        raise Refused.new(:below_committed, ledger.committed(country)) if tickets < ledger.committed(country)
      end

      def self.tell(pool, was)
        return if pool.tickets == was

        holders = Role.active.country_tos.where(country: pool.country).pluck(:user_id)
        Notify.create_for(holders, kind: "euro_pool_set", subject: pool)
      end
      private_class_method :write, :fits!, :tell
    end
  end
end
