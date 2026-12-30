# frozen_string_literal: true

module Organizer
  # The event's owner answers the judges who applied, on the tournament's Staff page or the league's Staff tab.
  class JudgeApplicationsController < OrganizerController
    require_owner

    def accept = answer(true)
    def decline = answer(false)

    private

    def answer(accept)
      event = role_event
      application = event.judge_applications.find(params.expect(:id))
      JudgeApplications::Decide.call(application: application, accept: accept, by: current_user)
      key = accept ? "judge_applications.accepted" : "judge_applications.declined"
      redirect_to back(event), notice: t(key, name: application.user.display_name)
    rescue JudgeApplications::Refused => e
      redirect_to back(event), alert: t("judge_applications.refused.#{e.message}")
    end

    def back(event)
      return organizer_league_path(event, tab: "staff") if event.is_a?(League)

      organizer_tournament_staff_index_path(event)
    end
  end
end
