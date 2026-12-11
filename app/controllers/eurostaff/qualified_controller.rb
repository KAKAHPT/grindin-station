# frozen_string_literal: true

module Eurostaff
  # /eurostaff/qualified: the tickets players won. The Final TO approves them (or sends them back) and marks them
  # paid; a TO sees the tickets of their own chain and asks to replace or release a player who cannot go.
  class QualifiedController < BaseController
    STEPS = { "approve" => Euro::Tickets::Approve, "send_back" => Euro::Tickets::SendBack,
              "paid" => Euro::Tickets::MarkPaid, "unpaid" => Euro::Tickets::UndoPaid }.freeze
    WITH = [{ player: :user }, :event_participant, { euro_event: [:event, { role: :user }] }].freeze

    def index
      @to_approve = tickets.given.includes(WITH).order(:created_at).to_a
      @qualified = qualified
      @unpaid = tickets.unpaid.count
      @paid = tickets.approved.count - @unpaid
      @changes = changes
    end

    def update
      step = STEPS[params[:step]] or return not_found
      ticket = tickets.find(params.expect(:id))
      step.call(by: access, ticket: ticket, note: params.dig(:ticket, :note))
      redirect_to eurostaff_qualified_path, notice: t("eurostaff.qualified.done.#{step::KIND}", name: ticket.name)
    end

    private

    def refused_path = eurostaff_qualified_path
    def tickets = Euro::Ticket.where(euro_event: visible_events)

    def qualified
      filtered(tickets.approved).includes(WITH, :changes_asked).order(approved_at: :desc)
        .page(params[:page].to_i.clamp(1, 10_000)).per(50)
    end

    def filtered(scope)
      scope = scope.where(paid_at: nil) if params[:paid] == "no"
      scope = scope.where.not(paid_at: nil) if params[:paid] == "yes"
      text = params[:q].to_s.strip
      return scope if text.empty?

      like = "%#{Euro::Ticket.sanitize_sql_like(text)}%"
      scope.left_joins(player: :user).where("users.name ILIKE :q OR players.guest_name ILIKE :q", q: like)
    end

    # The requests about a qualified player this person has to answer, then the ones of their own chain.
    def changes
      Euro::TicketChange.where(ticket: tickets)
        .includes(messages: :author, role: [:user, { parent: :user }], new_participant: { player: :user },
                  ticket: [{ player: :user }, { euro_event: :event }])
        .order(Arel.sql("state IN ('with_country', 'with_final') DESC"), state_since: :desc).limit(30).to_a
    end
  end
end
