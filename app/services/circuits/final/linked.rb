# frozen_string_literal: true

module Circuits
  module Final
    # After the circuit's settings are saved: a final just set or changed makes its tournament invitation only (only
    # an invited account registers itself) and is audited. Nothing for a circuit ending by its standings. The flag is
    # written alone, so the final's own validations (its top cut against a closed field…) never fail the save.
    class Linked
      def self.call(circuit, by:)
        return unless circuit.final? && changed?(circuit)

        unless circuit.final_event.invitation_only
          circuit.final_event.update_columns(invitation_only: true, updated_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
        end
        Audit.record("circuit_final_set", actor: by, subject: circuit,
                                          final_event_id: circuit.final_event_id, final_spots: circuit.final_spots)
      end

      def self.changed?(circuit)
        %w[ending final_event_id final_spots].any? { |field| circuit.saved_change_to_attribute?(field) }
      end
    end
  end
end
