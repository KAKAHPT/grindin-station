# frozen_string_literal: true

module Eurostaff
  # More tickets for an accepted event: its TO asks (with a reason) and whoever holds the request answers. The
  # rules live in Euro::TicketRequests::*.
  class TicketRequestsController < BaseController
    STEPS = { "grant" => Euro::TicketRequests::Grant, "forward" => Euro::TicketRequests::Forward,
              "decline" => Euro::TicketRequests::Decline, "withdraw" => Euro::TicketRequests::Withdraw }.freeze

    def create
      entry = visible_events.find(params.expect(:id))
      sent = params.expect(more: %i[amount note])
      Euro::TicketRequests::Ask.call(by: access, euro_event: entry, amount: sent[:amount], note: sent[:note])
      done("asked", entry)
    end

    def update
      step = STEPS[params[:step]] or return not_found
      asked = Euro::TicketRequest.where(euro_event: visible_events).find(params.expect(:id))
      step.call(by: access, request: asked, **answers)
      done(step::KIND, asked.euro_event)
    end

    private

    def done(kind, entry)
      redirect_to eurostaff_events_path, notice: t("eurostaff.more.done.#{kind}", event: entry.event&.name)
    end

    def refused_path = eurostaff_events_path
    def answers = params.fetch(:more, {}).permit(:amount, :note).to_h.symbolize_keys.slice(:amount, :note)
  end
end
