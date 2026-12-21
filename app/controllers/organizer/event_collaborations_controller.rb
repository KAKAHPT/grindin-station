# frozen_string_literal: true

module Organizer
  # The event's owner invites another organization to organize the event together, or stops it (the Staff page of a
  # tournament, the Staff tab of a league; owner, 2026-12-21). The organization answers on CollaborationsController.
  class EventCollaborationsController < OrganizerController
    require_owner

    def create
      event = role_event
      form = params.expect(collaboration: %i[organizer give_access])
      Collaborations::Invite.call(event: event, organizer: find_organizer(form[:organizer]),
                                  give_access: form[:give_access], by: current_user)
      redirect_to back(event), notice: t("organizer.collaborations.invited")
    rescue Collaborations::Refused => e
      redirect_to back(event), alert: t("organizer.collaborations.refused.#{e.message}")
    end

    def destroy
      event = role_event
      Collaborations::End.call(collaboration: event.event_collaborations.find(params.expect(:id)), by: current_user)
      redirect_to back(event), notice: t("organizer.collaborations.removed")
    rescue Collaborations::Refused => e
      redirect_to back(event), alert: t("organizer.collaborations.refused.#{e.message}")
    end

    private

    # By "@handle", else by the organization's shown name (its own, else its person's), case ignored; two with
    # the same name ask for the handle.
    def find_organizer(text)
      text = text.to_s.squish
      scope = EventOrganizer.joins(:user).where(suspended_at: nil, users: { anonymized_at: nil })
      return scope.find_by(users: { handle: text.delete_prefix("@").downcase }) if text.start_with?("@")

      matches = scope.where("LOWER(COALESCE(event_organizers.name, users.name)) = ?", text.downcase).limit(2).to_a
      Collaborations.refuse!("same_name") if matches.size > 1
      matches.first
    end

    def back(event)
      return organizer_league_path(event, tab: "staff") if event.is_a?(League)

      organizer_tournament_staff_index_path(event)
    end
  end
end
