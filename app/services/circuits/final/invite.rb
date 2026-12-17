# frozen_string_literal: true

module Circuits
  module Final
    # Invite N (owner, 2026-12-17): every seat of the circuit's final not invited yet gets an invitation of the final
    # tournament and its e-mail. Under the final's row lock and in one insert that skips a user already invited, so
    # two clicks invite and mail each player once. Returns the number of new invitations.
    class Invite
      def self.call(circuit, by:) = new(circuit, by).call

      def initialize(circuit, by)
        @circuit = circuit
        @by = by
      end

      def call
        final = @circuit.final_event
        check!(final)
        created = final.with_lock { insert(final, FinalList.new(@circuit).to_invite.map { |row| row.player.user_id }) }
        created.each { |invitation| InvitationsMailer.invited(invitation).deliver_later }
        Audit.record("circuit_final_invited", actor: @by, subject: @circuit, event: final, count: created.size)
        created.size
      end

      # Why a final that takes no registrations cannot be invited to (the Final section says the same).
      CLOSED_REASONS = { "draft" => :final_not_open, "canceled" => :final_canceled }.freeze
      def self.closed_reason(final) = CLOSED_REASONS.fetch(final.state, :final_closed)

      private

      def check!(final)
        raise Refused, :no_final unless @circuit.final? && final
        raise Refused, :not_ready unless FinalList.new(@circuit).ready?
        raise Refused, Invite.closed_reason(final) unless final.registration_open?
      end

      # One insert for every seat; a user already invited is skipped by the unique [event, user] index.
      def insert(final, user_ids)
        return [] if user_ids.empty?

        rows = user_ids.map { |user_id| { event_id: final.id, user_id: user_id, invited_by_id: @by.id } }
        added = EventInvitation.insert_all(rows, unique_by: %i[event_id user_id], returning: :id) # rubocop:disable Rails/SkipsModelValidations
        ids = added.rows.flatten
        EventInvitation.where(id: ids).preload(:user, :event).to_a
      end
    end
  end
end
