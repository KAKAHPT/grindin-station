# frozen_string_literal: true

module Circuits
  module Final
    # Put back (owner, 2026-12-17): a taken-out player is in the final's list again, at their place in the standings.
    class PutBack
      def self.call(circuit, player, by:)
        deleted = CircuitFinalRemoval.where(circuit: circuit, player: player).delete_all
        circuit.final_removals.reset
        return if deleted.zero?

        Audit.record("circuit_final_put_back", actor: by, subject: circuit, event: circuit.final_event,
                                               player_id: player.id)
      end
    end
  end
end
