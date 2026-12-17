# frozen_string_literal: true

module Invitations
  # "I can't go" (owner, 2026-12-17): the invited player says no. The invitation stays, marked declined, so the
  # organizer sees the answer, the player can no longer register on it (EventInvitation.standing) and, in a circuit's
  # final, the seat passes on (Circuits::FinalList). Under the invitation's row lock: answering twice tells once.
  class Decline
    STATES = %w[registration_open registration_closed].freeze

    # Whether an invited player may still answer: an invitation-only event before it starts.
    def self.open?(event) = event.invitation_only && STATES.include?(event.state)

    def self.call(invitation, by:)
      invitation.with_lock do
        next if invitation.declined?

        invitation.update!(declined_at: Time.current)
        Audit.record("invitation_declined", actor: by, subject: invitation, event: invitation.event)
        Notify.organizers(invitation.event, kind: "invitation_declined", subject: invitation)
      end
    end
  end
end
