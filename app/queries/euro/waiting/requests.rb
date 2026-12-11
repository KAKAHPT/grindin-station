# frozen_string_literal: true

module Euro
  class Waiting
    # The requests that climb the chain: events asked into the circuit, more tickets, replacing a qualified player.
    class Requests
      PEOPLE = { role: [:user, { parent: :user }] }.freeze
      # prefix of the kind => [records, the page section, how to reach the circuit event]
      SOURCES = {
        event: [-> { Event.in_circuit.includes(:event, PEOPLE) }, :events, :itself.to_proc],
        more: [-> { TicketRequest.open.includes(PEOPLE, euro_event: :event) }, :events, :euro_event.to_proc],
        change: [-> { TicketChange.open.includes(PEOPLE, ticket: { euro_event: :event }) }, :qualified,
                 :euro_event.to_proc]
      }.freeze

      def initialize(access)
        @access = access
      end

      def items = SOURCES.keys.flat_map { |name| to_answer(name) + own(name) }

      def everything
        SOURCES.keys.flat_map do |name|
          records(name).where(state: %w[with_country with_final sent_back]).map { |one| item(name, one, mine: false) }
        end
      end

      private

      def records(name) = SOURCES.fetch(name).first.call

      def to_answer(name)
        list = []
        list += records(name).where(state: "with_final").to_a if @access.final?
        list += records(name).where(state: "with_country", role: @access.role.regionals).to_a if @access.country_to?
        list.map { |one| item(name, one, mine: true) }
      end

      # The viewer's own requests still open; one sent back to them is theirs to fix (events only).
      def own(name)
        role = @access.role
        return [] unless role && !role.final_to?

        records(name).where(role: role, state: %w[with_country with_final sent_back])
          .reject { |one| name != :event && one.state == "sent_back" }
          .map { |one| item(name, one, mine: one.state == "sent_back") }
      end

      def item(name, one, mine:)
        _, section, entry = SOURCES.fetch(name)
        Item.new(kind: :"#{name}_#{one.state}", subject: one, entry: entry.call(one), since: one.state_since,
                 holder: one.holder, mine: mine, section: section)
      end
    end
  end
end
