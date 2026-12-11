# frozen_string_literal: true

module Eurostaff
  # A qualified player cannot go: the event's TO asks to replace them or release the ticket, and the request
  # climbs the chain. Rules in Euro::TicketChanges::*.
  class TicketChangesController < BaseController
    STEPS = { "send_on" => Euro::TicketChanges::SendOn, "send_back" => Euro::TicketChanges::SendBack,
              "accept" => Euro::TicketChanges::Accept, "decline" => Euro::TicketChanges::Decline,
              "withdraw" => Euro::TicketChanges::Withdraw }.freeze

    def create
      ticket = tickets.find(params.expect(:id))
      sent = params.expect(change: %i[kind participant_id note])
      Euro::TicketChanges::Ask.call(by: access, ticket: ticket, kind: sent[:kind], note: sent[:note],
                                    participant_id: sent[:participant_id].presence)
      done("asked", ticket)
    end

    def update
      step = STEPS[params[:step]] or return not_found
      change = Euro::TicketChange.where(ticket: tickets).find(params.expect(:id))
      step.call(by: access, request: change, note: params.dig(:change, :note))
      done(step::KIND, change.ticket)
    end

    private

    def done(kind, ticket)
      redirect_to eurostaff_qualified_path, notice: t("eurostaff.changes.done.#{kind}", name: ticket.name)
    end

    def refused_path = eurostaff_qualified_path
    def tickets = Euro::Ticket.where(euro_event: visible_events)
  end
end
