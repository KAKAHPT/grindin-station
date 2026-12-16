# frozen_string_literal: true

module Road
  module Tickets
    # Nobody picked by the deadline (owner, 2026-12-16): Grindin fills the empty tickets, in number order, with the
    # players by final place, passing over a player who already holds a ticket of this event or whose account holds
    # one of another qualifier still on the Road. The organizer's own picks stay and the organizer can still change
    # everything on the holders card.
    class AutoGive
      # The tickets it gave; none when it is not due (module off, not finished, before the deadline, already
      # given by Grindin, every ticket held). Marks the event given even when players ran out.
      def self.call(event) = new(event).call

      def initialize(event)
        @event = event
      end

      def call
        return [] unless Features.on?(:road)

        @event.with_lock { due? ? give : [] }
      end

      private

      def due?
        @event.road_listed? && @event.state.to_s == "finished" && @event.road_auto_given_at.nil? &&
          @event.road_due_at.present? && @event.road_due_at <= Time.current && @event.road_tickets_left.positive?
      end

      def give
        fill
        @event.update_columns(road_auto_given_at: Time.current, # rubocop:disable Rails/SkipsModelValidations
                              road_passed_over_ids: @passed.map(&:id))
        Audit.record("road_tickets_auto_given", actor: nil, subject: @event, event: @event,
                                                holders: @given.to_h do |ticket|
                                                  [ticket.number.to_s, ticket.event_participant_id]
                                                end,
                                                passed_over: @passed.map(&:id))
        Notify.organizers(@event, kind: "road_tickets_auto_given", subject: @event)
        @given
      end

      # Walks the final standings until the empty numbers are filled; a player passed over for a ticket elsewhere
      # above the last one filled is remembered (the notice names them).
      def fill
        held = @event.road_tickets.to_a
        @numbers = (1..@event.road_ticket_count).to_a - held.map(&:number)
        @here = held.to_set(&:event_participant_id)
        @given = []
        @passed = []
        ranked.each do |entry|
          break if @numbers.empty?

          consider(entry)
        end
      end

      def consider(entry)
        return if @here.include?(entry.id)
        return @passed << entry if elsewhere.include?(entry.player.user_id)

        @given << @event.road_tickets.create!(event_participant: entry, number: @numbers.shift)
      end

      def ranked
        @ranked ||= @event.event_participants.where(waitlisted: false).where.not(final_position: nil)
          .order(:final_position).includes(:player).to_a
      end

      # Accounts among these players holding a ticket of another qualifier still on the Road. Guests have no account
      # and are never passed over for this.
      def elsewhere
        @elsewhere ||= held_by(ranked.filter_map { |entry| entry.player.user_id })
      end

      # Not taken off, not a draft or canceled; only tournaments hold tickets, and the state names cast only on
      # Tournament (on the joined table they would read as NULL).
      def held_by(user_ids)
        return Set.new if user_ids.empty?

        hidden = Tournament.states.values_at(*Event::HIDDEN_STATES)
        RoadTicket.joins(:event, event_participant: :player).where(players: { user_id: user_ids })
          .where.not(event_id: @event.id).where(events: { road_excluded: false })
          .where.not(events: { state: hidden }).distinct.pluck("players.user_id").to_set
      end
    end
  end
end
