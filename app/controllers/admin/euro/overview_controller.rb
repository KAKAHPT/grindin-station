# frozen_string_literal: true

module Admin
  module Euro
    # /admin/euro: everything waiting in the circuit and who holds it, the figures, the Final, what the staff may
    # do, country by country, and the module's latest activity.
    class OverviewController < BaseController
      def show
        @waiting = ::Euro::Waiting.everything
        @ledger = ::Euro::Ledger.new
        @countries = ::Euro::Countries.new(@ledger).rows
        @figures = figures
        @permissions = ::Euro::Permissions.all
        @final_tos = ::Euro::Role.active.final_tos.includes(:user)
        @activity = AuditEvent.where("action LIKE 'euro\\_%'").recent.includes(:actor_user).limit(10)
      end

      private

      def figures
        ticket_figures.merge(role_figures).merge(seats: championship.seats, pooled: @ledger.pooled,
                                                 events: ::Euro::Event.accepted.count)
      end

      def ticket_figures
        tickets = ::Euro::Ticket.live.group(:state).count
        approved = tickets.fetch("approved", 0)
        { qualified: approved, to_approve: tickets.fetch("given", 0), paid: approved - ::Euro::Ticket.unpaid.count }
      end

      def role_figures
        roles = ::Euro::Role.active.group(:role).count
        { country_tos: roles.fetch("country_to", 0), regional_tos: roles.fetch("regional_to", 0) }
      end
    end
  end
end
