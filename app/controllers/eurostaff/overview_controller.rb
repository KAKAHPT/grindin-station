# frozen_string_literal: true

module Eurostaff
  # /eurostaff: the viewer's role and the championship's figures. What waits for them comes first.
  class OverviewController < BaseController
    def show
      @role_counts = Euro::Role.active.group(:role).count
      @regionals = access.country_to? ? access.role.regionals.active.count : 0
      @ledger = Euro::Ledger.new
      @events = own_events
      count_tickets
      @spread = spread if access.final?
    end

    private

    def count_tickets
      tickets = Euro::Ticket.where(euro_event: visible_events)
      @qualified = tickets.approved.count
      @to_approve = tickets.given.count
      @unpaid = tickets.unpaid.count
    end

    # How the Final's seats are spread: every country with tickets, the most first, each with its country TO.
    def spread
      Euro::Role.country_rows(@ledger.pools.keys).select { |code, _| @ledger.pool(code).positive? }
        .sort_by { |code, _| [-@ledger.pool(code), code] }
    end

    def own_events = access.role ? Euro::Event.in_circuit.accepted.where(role: access.role).count : 0
  end
end
