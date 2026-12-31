# frozen_string_literal: true

module Organizer
  # Community → Invite to an event: the question first, with who gets none and why, then the sending
  # (Community::Invite).
  class CommunityInvitationsController < OrganizerController
    include CommunityWindow

    def window
      chosen?
      @list = Community::Invite.preview(**asked)
    end

    def create
      count = Community::Invite.call(**asked)
      sent t("community.invite.sent", count: count)
    end

    private

    def asked = { organizer: current_organizer, by: current_user, event: event, player_ids: player_ids }

    def event
      @event = Community::Invite.run_by(current_user).find_by(id: params[:event_id].to_s)
      @event || raise(Community::Refused, :not_yours)
    end
  end
end
