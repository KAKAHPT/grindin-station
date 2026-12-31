# frozen_string_literal: true

module Organizer
  # Community → Send a message: who gets it and the words, then the sending (Community::SendMessage).
  class CommunityMessagesController < OrganizerController
    include CommunityWindow

    def window
      chosen?
      @list = preview
    end

    def create
      message = Community::SendMessage.call(**asked, body: params[:body].to_s)
      sent t("community.message.sent", count: message.recipients)
    end

    private

    def asked = { organizer: current_organizer, by: current_user, player_ids: player_ids }

    def preview = Community::SendMessage.preview(**asked)

    # What was written stays, unless nobody chosen can be written to at all.
    def refuse(refused)
      @list = preview unless refused.reason.in?(%i[too_many not_yours too_often])
      super
    end
  end
end
