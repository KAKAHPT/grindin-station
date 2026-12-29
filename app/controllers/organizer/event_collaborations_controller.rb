# frozen_string_literal: true

module Organizer
  # The event's owner invites another organization to organize the event together, or stops it (the Staff page of a
  # tournament, the Staff tab of a league). The organization answers on CollaborationsController.
  class EventCollaborationsController < OrganizerController
    require_owner

    def create
      event = role_event
      form = params.expect(collaboration: %i[organizer organizer_id give_access])
      Collaborations::Invite.call(event: event, organizer: chosen_organizer(form), give_access: form[:give_access],
                                  by: current_user)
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

    # Picked from the list of names, else typed.
    def chosen_organizer(form)
      return EventOrganizer.offered.find_by(id: form[:organizer_id]) if form[:organizer_id].present?

      find_organizer(form[:organizer])
    end

    # Typed: by "@handle", else by the organization's shown name (its own, else its person's) as the Staff's list offers
    # it: compared with spaces squeezed (also a no-break space or a person's name saved with extra spaces) and capitals
    # ignored, so whatever the list offers is found (2026-12-21); two with the same name ask for the
    # handle. Active organizations are few, so they are compared here rather than in SQL.
    def find_organizer(text)
      key = match_key(text)
      scope = EventOrganizer.joins(:user).where(suspended_at: nil, users: { anonymized_at: nil }).includes(:user)
      return scope.find_by(users: { handle: key.delete_prefix("@") }) if key.start_with?("@")

      matches = scope.select { |organizer| match_key(organizer.name) == key }
      Collaborations.refuse!("same_name") if matches.size > 1
      matches.first
    end

    def match_key(text) = text.to_s.unicode_normalize(:nfkc).squish.downcase

    def back(event)
      return organizer_league_path(event, tab: "staff") if event.is_a?(League)

      organizer_tournament_staff_index_path(event)
    end
  end
end
