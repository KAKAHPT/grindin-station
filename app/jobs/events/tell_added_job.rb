# frozen_string_literal: true

module Events
  # A draft opened: the players with an account whom the organizer had put in it get the e-mail they would have got when
  # added (InvitationsMailer#added), now that its page opens for them.
  class TellAddedJob < ApplicationJob
    def perform(event)
      event.event_participants.playing.includes(player: :user).find_each do |participant|
        InvitationsMailer.added(participant, new_account: false).deliver_later if participant.player&.user
      end
    end
  end
end
