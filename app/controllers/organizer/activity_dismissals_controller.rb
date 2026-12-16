# frozen_string_literal: true

module Organizer
  # The X on a line of What happened (owner, 2026-12-13), like Needs you's: the part is drawn again in place. A line
  # returns when something new happens in it (OrganizerActivity, ActivityDismissal). Dismiss all is the activity's
  # only one since its titles went (owner, 2026-12-16): it clears what the Filter shows (scope = the pick): the alerts
  # and every line on All, the alerts on Needs you, that kind's lines on a kind of What happened.
  class ActivityDismissalsController < OrganizerController
    include OrganizerAlertStreams

    public_actions :create, :dismiss_all

    LINE_KINDS = %w[players rounds results].freeze

    def create
      key = params[:key].to_s
      return head :not_found unless OrganizerActivity.valid_key?(current_user, key)

      ActivityDismissal.dismiss!(current_user, key)
      redraw(happened: true)
    end

    def dismiss_all
      scope = params[:scope].to_s
      alerts = current_user.organizer_alerts && LINE_KINDS.exclude?(scope)
      happened = scope != "needs"
      read_alerts if alerts
      clear_lines(scope) if happened
      redraw(alerts: alerts, happened: happened)
    end

    private

    # Every alert the dashboard shows read, the viewer's other notices left as they are.
    def read_alerts
      current_user.notifications.unread.where(kind: OrganizerAlerts.kinds_for(current_user))
        .update_all(read_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
    end

    # A kind's lines one by one, shown or not (each returns when something new happens in it), or the whole list.
    def clear_lines(scope)
      return ActivityDismissal.dismiss!(current_user, ActivityDismissal::ALL) if LINE_KINDS.exclude?(scope)

      keys = OrganizerActivity.new(current_user).keys_of(scope.to_sym)
      keys.each { |key| ActivityDismissal.dismiss!(current_user, key) }
    end

    def redraw(alerts: false, happened: false)
      respond_to do |format|
        format.turbo_stream { render turbo_stream: (alerts ? alert_streams : []) + (happened ? [happened_stream] : []) }
        format.html { redirect_to organizer_root_path }
      end
    end

    def happened_stream
      turbo_stream.replace("dashboard_happened", partial: "organizer/dashboard/happened",
                                                 locals: { activity: OrganizerActivity.new(current_user) })
    end
  end
end
