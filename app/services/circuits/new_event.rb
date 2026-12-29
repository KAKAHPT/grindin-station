# frozen_string_literal: true

module Circuits
  # Tells the people who saved a circuit of an event that came into it, under the bell: when it is made there, put there
  # or its request is approved, once it is open to everyone. Once per person and event, and nothing more to whoever
  # already heard of it from its organizer, runs it or is in it. Called from Follows::NewEventJob only.
  module NewEvent
    KIND = "saved_circuit_event"

    extend self

    # Another circuit than the one last told of it.
    def news?(event) = event.circuit_id.present? && event.circuit_told_id != event.circuit_id && event.open_to_everyone?

    # The mark and the notices are written together, under the event's lock.
    def announce(event)
      return unless Features.on?(:circuits)

      event.with_lock do
        next if !news?(event) || event.hidden_from_public?

        event.update_columns(circuit_told_id: event.circuit_id) # rubocop:disable Rails/SkipsModelValidations
        Notify.create_for(savers(event), kind: KIND, subject: event)
      end
    end

    private

    def savers(event)
      host = event.circuit.event_organizer
      return [] if host.suspended? || host.hidden_by_admin?

      User.where(id: event.circuit.saved_circuits.select(:user_id), blocked_at: nil, anonymized_at: nil)
        .where.not(id: [host.user_id, *Follows::NewEvent.knowing(event)]).ids
    end
  end
end
