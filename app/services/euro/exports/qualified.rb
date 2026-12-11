# frozen_string_literal: true

module Euro
  module Exports
    # The players holding a ticket (waiting for approval or approved) in the given circuit events, by country,
    # event and place. Names only: no e-mail address leaves the site here.
    module Qualified
      HEADERS = %w[player handle country event place given_by state approved_on paid_on].freeze
      WITH = [{ player: :user }, :event_participant, { euro_event: [:event, { role: :user }] }].freeze

      def self.call(events)
        tickets = Ticket.live.where(euro_event: events).includes(WITH).sort_by { |ticket| order(ticket) }
        ::Exports::CsvFile.generate(HEADERS, tickets.map { |ticket| row(ticket) })
      end

      def self.row(ticket)
        entry = ticket.euro_event
        [*who(ticket.player), entry.country, entry.event&.name, ticket.event_participant&.final_position,
         entry.role.user.name, state(ticket), day(ticket.approved_at), day(ticket.paid_at)]
      end

      def self.who(player) = [name(player), player&.user&.handle]
      def self.day(time) = time&.to_date&.iso8601

      def self.name(player) = player&.name || I18n.t("accounts.removed_player")
      def self.state(ticket) = ticket.approved? ? "approved" : "to_approve"

      def self.order(ticket)
        entry = ticket.euro_event
        [entry.country, entry.event&.name.to_s, ticket.event_participant&.final_position || 9999, ticket.created_at]
      end
    end
  end
end
