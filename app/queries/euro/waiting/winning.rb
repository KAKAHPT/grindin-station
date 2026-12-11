# frozen_string_literal: true

module Euro
  class Waiting
    # Tickets that wait for someone: to give (the event's TO, once its tournament is finished), to approve and
    # not paid (the Final TO). One line per circuit event, with how many.
    class Winning
      def initialize(access)
        @access = access
      end

      def items
        return [] unless @access.staff?

        list = []
        list += to_give(finished.where(role: @access.role), mine: true) if @access.role && !@access.role.final_to?
        list += final_lines(mine: true) if @access.final?
        list
      end

      def everything = to_give(finished, mine: false) + final_lines(mine: false)

      private

      def finished
        Event.accepted.joins(:event).where(events: { state: ::Tournament.states.fetch("finished") })
          .includes(:event, role: :user)
      end

      def to_give(entries, mine:)
        given = Ticket.live.group(:euro_event_id).count
        entries.filter_map do |entry|
          left = entry.tickets - given.fetch(entry.id, 0)
          next unless left.positive?

          Item.new(kind: :to_give, subject: entry, entry: entry, since: entry.event.updated_at, holder: entry.role,
                   mine: mine, section: :events, number: left)
        end
      end

      # Both lists read their events in one query.
      def final_lines(mine:)
        sums = { to_approve: sums(Ticket.given, :created_at), not_paid: sums(Ticket.unpaid, :approved_at) }
        entries = Event.where(id: sums.values.flatten(1).map(&:first)).includes(:event).index_by(&:id)
        sums.flat_map do |kind, rows|
          rows.map do |id, count, since|
            Item.new(kind: kind, subject: entries.fetch(id), entry: entries.fetch(id), since: since, holder: :final,
                     mine: mine, section: :qualified, number: count)
          end
        end
      end

      def sums(tickets, stamp)
        tickets.group(:euro_event_id).pluck(:euro_event_id, Arel.star.count, Ticket.arel_table[stamp].minimum)
      end
    end
  end
end
