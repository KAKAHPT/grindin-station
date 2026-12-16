# frozen_string_literal: true

module Organizer
  # The X on a line of What happened (owner, 2026-12-13), like Needs you's: the part is drawn again in place, with its
  # half of the dashboard's bar (count and latest line). A line returns when something new happens in it
  # (OrganizerActivity, ActivityDismissal). Dismiss all clears by scope: the alerts on needs (the foot of Needs you's
  # list), every line on happened (the foot of What happened's list), both on anything else (owner, 2026-12-16).
  class ActivityDismissalsController < OrganizerController
    include OrganizerAlertStreams

    public_actions :create, :dismiss_all

    def create
      key = params[:key].to_s
      return head :not_found unless OrganizerActivity.valid_key?(current_user, key)

      ActivityDismissal.dismiss!(current_user, key)
      redraw(happened: true)
    end

    def dismiss_all
      scope = params[:scope].to_s
      alerts = current_user.organizer_alerts && scope != "happened"
      happened = scope != "needs"
      read_alerts if alerts
      ActivityDismissal.dismiss!(current_user, ActivityDismissal::ALL) if happened
      redraw(alerts: alerts, happened: happened)
    end

    private

    # Every alert the dashboard shows read, the viewer's other notices left as they are.
    def read_alerts
      current_user.notifications.unread.where(kind: OrganizerAlerts.kinds_for(current_user))
        .update_all(read_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
    end

    def redraw(alerts: false, happened: false)
      respond_to do |format|
        format.turbo_stream { render turbo_stream: (alerts ? alert_streams : []) + (happened ? happened_stream : []) }
        format.html { redirect_to organizer_root_path }
      end
    end

    def happened_stream
      activity = OrganizerActivity.new(current_user)
      [turbo_stream.replace("dashboard_happened", partial: "organizer/dashboard/happened",
                                                  locals: { activity: activity }),
       turbo_stream.replace("dashboard_happened_half", partial: "organizer/dashboard/happened_half",
                                                       locals: { activity: activity })]
    end
  end
end
