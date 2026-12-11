# frozen_string_literal: true

module Euro
  module Tickets
    # The TO of a finished circuit event gives its tickets to players of its final standings. Never more than the
    # event has left, and never to a player who already holds one. Each ticket then waits for the Final TO.
    class Give
      def self.call(by:, euro_event:, participant_ids:)
        new(by, euro_event).call(Array(participant_ids).compact_blank.uniq)
      rescue ActiveRecord::RecordNotUnique
        raise Refused, :already_qualified
      end

      def initialize(by, entry)
        @by = by
        @entry = entry
      end

      def call(ids)
        Championship.current.with_lock do
          ActiveRecord::Base.transaction(requires_new: true) do
            @entry.reload
            check
            give(winners(ids))
          end
        end
      end

      private

      def check
        raise Refused, :not_allowed unless @entry.accepted? && Chain.acts_for?(@by, @entry)
        raise Refused, :tournament_gone if @entry.tournament_gone?
        raise Refused, :not_finished unless @entry.event.finished?
      end

      def winners(ids)
        raise Refused, :nobody_picked if ids.empty?

        picked = Chain.placed(@entry).where(id: ids).includes(:player).order(:final_position).to_a
        raise Refused, :not_a_player if picked.size != ids.size

        fits!(picked)
        picked
      end

      def fits!(picked)
        over = picked.size - @entry.tickets_to_give
        raise Refused.new(:too_many, over) if over.positive?
        raise Refused, :already_qualified if Ticket.live.exists?(player_id: picked.map(&:player_id))
      end

      def give(picked)
        tickets =
          picked.map do |participant|
            Ticket.create!(euro_event: @entry, player: participant.player, event_participant: participant,
                           state: "given", given_by: @by.user)
          end
        tickets.each { |ticket| Chain.audit_ticket("given", @by, ticket) }
        Notify.create_for(Chain.final_holders, kind: "euro_ticket_to_approve", subject: @entry)
        tickets
      end
    end
  end
end
