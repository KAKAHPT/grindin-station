# frozen_string_literal: true

module Eurostaff
  # /eurostaff/events: the tournaments asked into the circuit. Each person sees the requests of their own chain
  # (the Final TO all of them, a country TO their country's, a regional TO their own) and takes the steps that are
  # theirs; the rules live in Euro::Events::*.
  class EventsController < BaseController
    STEPS = { "send_on" => Euro::Events::SendOn, "accept" => Euro::Events::Accept,
              "send_back" => Euro::Events::SendBack, "decline" => Euro::Events::Decline,
              "withdraw" => Euro::Events::Withdraw, "resubmit" => Euro::Events::Resubmit }.freeze
    CIRCUIT_PER_PAGE = 30

    def index
      entries = visible_events.includes(:event, role: [:user, { parent: :user }], messages: :author)
      @to_answer = to_answer(entries)
      @mine = own(entries)
      @circuit = circuit(entries)
      @ledger = Euro::Ledger.new
      @given = Euro::Ticket.live.group(:euro_event_id).count
      @more = more_requests
    end

    def create
      sent = params.expect(entry: %i[event_id tickets note for_to])
      tournament = ::Tournament.find_by(id: sent[:event_id]) or raise Euro::Refused, :not_your_tournament
      Euro::Events::Submit.call(by: access, event: tournament, tickets: sent[:tickets], note: sent[:note],
                                on_behalf_of: (to_of(tournament) if sent[:for_to].present?))
      redirect_to eurostaff_events_path, notice: t("eurostaff.events.done.submitted", event: tournament.name)
    end

    def update
      step = STEPS[params[:step]] or return not_found
      entry = visible_events.find(params.expect(:id))
      step.call(by: access, euro_event: entry, **answers)
      redirect_to eurostaff_events_path, notice: t("eurostaff.events.done.#{step::KIND}", event: entry.event.name)
    end

    OPEN_FIRST = Arel.sql("state IN ('with_country', 'with_final', 'sent_back') DESC")
    private_constant :OPEN_FIRST

    private

    def refused_path = eurostaff_events_path

    def answers = params.fetch(:entry, {}).permit(:tickets, :note).to_h.symbolize_keys.slice(:tickets, :note)

    # The circuit's events by date, 30 a page (every season adds more).
    def circuit(entries)
      sorted = entries.in_circuit.accepted.sort_by { |entry| entry.event.start_time }
      Kaminari.paginate_array(sorted).page(params[:page].to_i.clamp(1, 10_000)).per(CIRCUIT_PER_PAGE)
    end

    def to_answer(entries)
      asked = waiting.items.select { |item| item.mine && item.kind.start_with?("event_") }
      entries.where(id: asked.map { |item| item.subject.id }).order(:state_since)
    end

    # Requests for more tickets of this person's chain: the open ones and the latest closed.
    def more_requests
      Euro::TicketRequest.where(euro_event: visible_events)
        .includes(messages: :author, euro_event: :event, role: [:user, { parent: :user }])
        .order(Arel.sql("state IN ('with_country', 'with_final') DESC"), state_since: :desc).limit(40).to_a
    end

    # The viewer's own requests that are not in the circuit: on their way, to fix, and the last closed ones.
    def own(entries)
      return [] unless access.role && !access.role.final_to?

      entries.where(role: access.role).where.not(state: "accepted").order(OPEN_FIRST, state_since: :desc).limit(20)
        .reject { |entry| entry.pending? && entry.tournament_gone? }
    end

    # The TO a tournament belongs to (the Final TO adds events for them): the highest role of its organizer.
    def to_of(tournament)
      Euro::Role.active.where(event_organizer_id: tournament.event_organizer_id).where.not(role: "final_to")
        .min_by { |role| Euro::Role::ROLES.index(role.role) } or raise Euro::Refused, :not_your_tournament
    end
  end
end
