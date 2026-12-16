# frozen_string_literal: true

module Road
  module Tickets
    # The organizers' pick of who holds each ticket of a qualifier (holders card, owner 2026-12-16). holders is
    # { "1" => participant id or blank, … }; a blank number stays empty. Replaces the event's rows under its lock; a
    # ticket kept on the same player keeps who gave it (Grindin's automatic pick included). Audited.
    class Save
      def self.call(event:, holders:, by:) = new(event, holders, by).call

      def initialize(event, holders, by)
        @event = event
        @holders = holders.to_h
        @by = by
      end

      def call
        @event.with_lock do
          raise Refused, :not_open unless Tickets.open?(@event)

          wanted = check(parse)
          replace(wanted)
          Audit.record("road_tickets_saved", actor: @by, subject: @event, event: @event,
                                             holders: wanted.transform_keys(&:to_s))
        end
        @event.road_tickets.reload.to_a
      end

      private

      def parse
        @holders.each_with_object({}) do |(number, id), wanted|
          number = Integer(number.to_s, exception: false)
          raise Refused, :too_many unless number&.between?(1, @event.road_ticket_count.to_i)

          wanted[number] = id.to_s if id.present?
        end.sort.to_h
      end

      def check(wanted)
        raise Refused, :twice if wanted.values.uniq.size < wanted.size

        @entries = Tickets.choices(@event).index_by(&:id)
        raise Refused, :not_in_event unless (wanted.values - @entries.keys).empty?

        wanted
      end

      def replace(wanted)
        before = @event.road_tickets.to_a.index_by(&:number)
        @event.road_tickets.delete_all
        wanted.each do |number, id|
          kept = before[number]&.event_participant_id == id
          @event.road_tickets.create!(number: number, event_participant: @entries.fetch(id),
                                      given_by_id: kept ? before[number].given_by_id : @by.id)
        end
      end
    end
  end
end
