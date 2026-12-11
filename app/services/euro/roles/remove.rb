# frozen_string_literal: true

module Euro
  module Roles
    # Takes a role away; the row stays for the history. A country TO with regional TOs is refused
    # (:has_regionals): they are removed or moved first. Events still to play, tickets still to give and tickets
    # waiting for approval are settled first too. Under the championship's lock, like every ticket writer.
    class Remove
      def self.call(by:, role:)
        Championship.current.with_lock do
          refusal = refusal(role.reload)
          next refusal if refusal

          finish(by: by, role: role)
          true
        end
      end

      # Why the role cannot end yet (the key of the message), or nil.
      def self.refusal(role)
        return :has_regionals if role.regionals.active.exists?
        return :has_events if open_events?(role)
        return :has_tickets_to_give if tickets_to_give?(role)

        :has_tickets_to_approve if Ticket.given.exists?(euro_event: role.circuit_events)
      end

      # Ends one role, whatever is under it: audited, and its holder told unless `tell` is false.
      def self.finish(by:, role:, tell: true)
        settle(role)
        # No validations: an account being deleted must never be held back by an old row that would not pass.
        role.update_columns(removed_at: Time.current, updated_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
        Audit.record("euro_role_removed", actor: by, subject: role, role: role.role, country: role.country,
                                          user_id: role.user_id)
        Notify.create_for([role.user_id], kind: "euro_role_removed", subject: role) if tell
      end

      # Accepted events whose tournament is still to finish: they are played out (or canceled) first.
      def self.open_events?(role)
        role.circuit_events.accepted.joins(:event)
          .where.not(events: { state: ::Tournament.states.values_at("finished", "canceled") }).exists?
      end

      # Finished events with tickets still to give: they are given or closed first.
      def self.tickets_to_give?(role)
        role.circuit_events.accepted.joins(:event).where(events: { state: ::Tournament.states.fetch("finished") })
          .any? { |entry| entry.tickets_to_give.positive? }
      end

      # What a leaving TO leaves behind: requests still on their way are withdrawn, and a regional TO's share
      # shrinks to what their events hold, so the rest returns to the country's pool.
      def self.settle(role)
        now = Time.current
        [role.circuit_events.pending, TicketRequest.open.where(role: role), TicketChange.open.where(role: role)]
          .each { |waiting| waiting.update_all(state: "withdrawn", state_since: now, updated_at: now) } # rubocop:disable Rails/SkipsModelValidations
        return unless role.regional_to?

        role.update_columns(tickets: Ledger.new.used(role)) # rubocop:disable Rails/SkipsModelValidations
      end
      private_class_method :refusal, :open_events?, :tickets_to_give?, :settle
    end
  end
end
