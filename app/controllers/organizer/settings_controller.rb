# frozen_string_literal: true

module Organizer
  # Organizer mode → Settings (owner, 2026-12-10): the person's own choices for Organizer mode. For now the alerts on
  # top of the dashboard: on or off, and a tick per kind (the bell keeps its notices either way).
  class SettingsController < OrganizerController
    public_actions :show, :update
    layout "application"

    def show; end

    def update
      choices = params.expect(user: [:organizer_alerts, { organizer_alert_kinds: [] }])
      ticked = choices.delete(:organizer_alert_kinds)
      choices[:organizer_alerts_off] = OrganizerAlerts::KINDS - ticked unless ticked.nil?
      current_user.update!(choices)
      redirect_to organizer_settings_path, notice: t("organizer.mode_settings.saved")
    end
  end
end
