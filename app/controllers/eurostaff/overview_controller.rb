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
    end

    private

    def count_tickets
      tickets = Euro::Ticket.where(euro_event: visible_events)
      @qualified = tickets.approved.count
      @to_approve = tickets.given.count
    end

    def own_events = access.role ? Euro::Event.in_circuit.accepted.where(role: access.role).count : 0
  end
end
