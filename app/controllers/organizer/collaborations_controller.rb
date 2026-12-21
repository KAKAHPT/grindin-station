# frozen_string_literal: true

module Organizer
  # Organize together (2026-12-21): the invitations an organization received to organize another's event, with
  # Accept / Decline, and the events it organizes with others, with Leave. The bell's notices open this page.
  class CollaborationsController < OrganizerController
    require_organizer

    def index
      rows = current_organizer.event_collaborations.live.includes(event: :event_organizer).order(created_at: :desc).to_a
      @invites, @current = rows.partition(&:pending?)
    end

    def accept = answer(true)
    def decline = answer(false)

    def leave
      Collaborations::End.call(collaboration: collaboration, by: current_user)
      redirect_to organizer_collaborations_path, notice: t("organizer.collaborations.left")
    rescue Collaborations::Refused => e
      redirect_to organizer_collaborations_path, alert: t("organizer.collaborations.refused.#{e.message}")
    end

    private

    def answer(accept)
      Collaborations::Answer.call(collaboration: collaboration, accept: accept, by: current_user)
      redirect_to organizer_collaborations_path,
                  notice: t(accept ? "organizer.collaborations.accepted" : "organizer.collaborations.declined")
    rescue Collaborations::Refused => e
      redirect_to organizer_collaborations_path, alert: t("organizer.collaborations.refused.#{e.message}")
    end

    def collaboration = current_organizer.event_collaborations.find(params.expect(:id))
  end
end
