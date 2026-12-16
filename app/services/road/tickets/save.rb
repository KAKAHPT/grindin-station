# frozen_string_literal: true

module Road
  module Tickets
    # The organizers' pick of who holds each ticket of a qualifier (holders card, owner 2026-12-16). holders is
    # { "1" => participant id or blank, … }; a blank number stays empty. Under the event's lock it takes away and adds
    # only the tickets that change: a ticket kept on the same player stays as it was (who gave it, Grindin's automatic
    # pick included, and its date). Audited. seen is the card's mark of Grindin's pick when the page was drawn
    # (Tickets.seen_mark); a different one now means Grindin gave the tickets meanwhile, refused :changed (nil: no
    # check).
    class Save
      def self.call(event:, holders:, by:, seen: nil) = new(event, holders, by, seen).call

      def initialize(event, holders, by, seen)
        @event = event
        @holders = holders.to_h
        @by = by
        @seen = seen
      end

      def call
        @event.with_lock do
          raise Refused, :not_open unless Tickets.open?(@event)
          raise Refused, :changed unless @seen.nil? || @seen.to_s == Tickets.seen_mark(@event)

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

      # Takes away first (a player may move to another number), then adds; unchanged tickets are not touched.
      def replace(wanted)
        kept = take_away_changed(wanted)
        wanted.except(*kept).each do |number, id|
          @event.road_tickets.create!(number: number, event_participant: @entries.fetch(id), given_by_id: @by.id)
        end
      end

      # Deletes the tickets that are no longer as wanted; the numbers of those kept.
      def take_away_changed(wanted)
        kept, changed = @event.road_tickets.to_a.partition { |row| wanted[row.number] == row.event_participant_id }
        RoadTicket.where(id: changed.map(&:id)).delete_all
        kept.map(&:number)
      end
    end
  end
end
