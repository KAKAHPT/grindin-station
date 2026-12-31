# frozen_string_literal: true

# Sent when an organizer invites an account to an invitation-only event, or offers a waiting player a place.
class InvitationsMailer < ApplicationMailer
  helper EventZoneHelper

  # organizer: who invites, when it is not the event's own.
  def invited(invitation, organizer: nil)
    @user = invitation.user
    @event = invitation.event
    @organizer = organizer || @event.event_organizer
    mail subject: t("invitations_mailer.invited.subject", event: @event.name), to: @user.email_address
  end

  # Sent when an organizer adds a player by e-mail. new_account: the address had none, so it says how to choose a
  # password.
  def added(participant, new_account:)
    @user = participant.player.user
    @event = participant.event
    @new_account = new_account
    mail subject: t("invitations_mailer.added.subject", event: @event.name), to: @user.email_address
  end

  # Sent when an organizer offers a waiting-list player a place (EventParticipant#offer_place!).
  def waitlist_place(participant)
    @user = participant.player.user
    @event = participant.event
    mail subject: t("invitations_mailer.waitlist_place.subject", event: @event.name), to: @user.email_address
  end
end
