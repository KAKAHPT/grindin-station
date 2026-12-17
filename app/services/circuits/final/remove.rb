# frozen_string_literal: true

module Circuits
  module Final
    # Take out (owner, 2026-12-17): the player leaves the final's list (the next one in the standings takes the seat)
    # and a standing invitation of theirs to the final is taken back. Never a player already in the final: they drop
    # from its roster. Under the circuit's row lock: taking out twice changes nothing.
    class Remove
      def self.call(circuit, player, by:) = new(circuit, player, by).call

      def initialize(circuit, player, by)
        @circuit = circuit
        @final = circuit.final_event
        @player = player
        @by = by
      end

      def call
        raise Refused, :no_final unless @final
        raise Refused, :registered if @final.event_participants.playing.exists?(player_id: @player.id)

        @circuit.with_lock { remove unless @circuit.final_removals.exists?(player: @player) }
      end

      private

      def remove
        @circuit.final_removals.create!(player: @player, removed_by: @by)
        @final.event_invitations.standing.where(user_id: @player.user_id).destroy_all if @player.user_id
        Audit.record("circuit_final_removed", actor: @by, subject: @circuit, event: @final, player_id: @player.id)
      end
    end
  end
end
