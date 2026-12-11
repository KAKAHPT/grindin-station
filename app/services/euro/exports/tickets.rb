# frozen_string_literal: true

module Euro
  module Exports
    # One line per live circuit event of the given ones: whose it is, its state and where its tickets stand.
    module Tickets
      HEADERS = %w[country to role event date state tickets given approved paid to_give].freeze

      def self.call(events)
        entries = events.live.includes(:event, role: :user).sort_by { |entry| [entry.country, entry.event&.name.to_s] }
        counts = counts_for(entries)
        ::Exports::CsvFile.generate(HEADERS, entries.map { |entry| row(entry, counts) })
      end

      def self.row(entry, counts)
        given, approved, paid = counts.fetch(entry.id, [0, 0, 0])
        [entry.country, *whose(entry.role), entry.event&.name, date(entry.event), entry.state, entry.tickets,
         given, approved, paid, [entry.tickets - given, 0].max]
      end

      def self.whose(role) = [role.user.name, role.role]

      # The tournament's day; blank while its date is to be announced.
      def self.date(event) = (event.start_time&.to_date&.iso8601 unless event.nil? || event.date_tba)

      # { euro event id => [live, approved, paid] } in one query.
      def self.counts_for(entries)
        Ticket.live.where(euro_event_id: entries.map(&:id)).group(:euro_event_id)
          .pluck(:euro_event_id, Arel.sql("COUNT(*)"), Arel.sql("COUNT(*) FILTER (WHERE state = 'approved')"),
                 Arel.sql("COUNT(paid_at)"))
          .to_h { |id, *figures| [id, figures] }
      end
    end
  end
end
