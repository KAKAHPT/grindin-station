# frozen_string_literal: true

# The turbo streams that redraw Organizer mode's alerts in place after some were read: the alerts, the dashboard's
# Need you figure (the alerts' only count since their title went, owner 2026-12-16) and the bell's count.
module OrganizerAlertStreams
  private

  def alert_streams
    alerts = OrganizerAlerts.new(current_user)
    [turbo_stream.replace("organizer_alerts", partial: "organizer/dashboard/alerts", locals: { alerts: alerts }),
     turbo_stream.replace("dashboard_need_you", partial: "organizer/dashboard/need_you", locals: { alerts: alerts }),
     turbo_stream.replace("notifications_unread_count", partial: "notifications/unread_count",
                                                        locals: { unread: current_user.unread_notifications_count })]
  end
end
