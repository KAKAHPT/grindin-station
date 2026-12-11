# frozen_string_literal: true

module Euro
  module Tickets
    # A country TO (or the Final TO) sets how many of the country's tickets one regional TO has. Refused past what
    # the pool has free (:over_pool, with the most it can be) or below what that TO's events hold (:below_used).
    class SetShare
      def self.call(by:, role:, tickets:)
        raise Refused, :not_allowed unless role.regional_to? && role.active? && allowed?(by, role)

        tickets = Amount.read(tickets)
        Championship.current.with_lock { write(by, role.reload, tickets) }
      end

      def self.allowed?(by, role)
        by.final? || (by.country_to? && by.role.id == role.parent_id)
      end

      def self.write(by, role, tickets)
        raise Refused, :not_allowed unless role.active?

        was = role.tickets
        fit!(role, tickets)
        role.update!(tickets: tickets)
        Audit.record("euro_share_set", actor: by.user, subject: role, country: role.country, from: was, to: tickets)
        Notify.create_for([role.user_id], kind: "euro_share_set", subject: role) unless tickets == was
        role
      end

      def self.fit!(role, tickets)
        ledger = Ledger.new
        most = ledger.pool_free(role.country) + role.tickets
        raise Refused.new(:over_pool, most) if tickets > most
        raise Refused.new(:below_used, ledger.used(role)) if tickets < ledger.used(role)
      end
      private_class_method :allowed?, :write, :fit!
    end
  end
end
