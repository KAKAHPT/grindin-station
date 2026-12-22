# frozen_string_literal: true

module ParticipantsHelper
  # What Drop asks before the swiss: a circuit's final (always by invitation) passes the seat on, and only the
  # organizer invites again.
  def cancel_registration_text(event)
    t(event.invitation_only && event.final_circuit ? "play.events.cancel_confirm_final" : "play.events.cancel_confirm")
  end

  # See EventParticipant#commander_text.
  def commander_text(participant)
    participant.commander_text
  end
end
