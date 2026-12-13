# frozen_string_literal: true

# The signed-in user's in-app notices, newest first: the page (all of them, or only the unread ones with
# filter=unread) and the bell's pop-up (the unread ones, each dismissable; dismissing marks a notice read, it stays on
# the page).
class NotificationsController < ApplicationController
  POPOVER_LIMIT = 8
  PAGE_LIMIT = 100

  def index
    @page = page_locals
  end

  def popover
    render html: helpers.turbo_frame_tag("notifications_popover", target: "_top") {
      render_to_string(partial: "popover_body", locals: popover_locals)
    }
  end

  def dismiss
    return dismiss_alert if params[:alert].present? && request.format.turbo_stream?

    mark_read(current_user.notifications.unread.where(id: params[:id]))
  end

  def mark_all_read
    mark_read(current_user.notifications.unread)
  end

  # Dismiss all on Organizer mode's alerts: every alert shown read, the other notices left as they are.
  def dismiss_alerts
    redraw_alerts(current_user.notifications.unread.where(kind: OrganizerAlerts.kinds_for(current_user)))
  end

  # An alert on Organizer mode's dashboard: marked read, then off to where it is dealt with.
  def open
    notification = current_user.notifications.find(params.expect(:id))
    notification.update!(read_at: Time.current) unless notification.read_at
    redirect_to helpers.notification_target(notification) || notifications_path(locale: params[:locale])
  end

  private

  # The X on an Organizer mode alert: read, then the alerts and the bell's count redrawn in place.
  def dismiss_alert = redraw_alerts(current_user.notifications.unread.where(id: params[:id]))

  def redraw_alerts(scope)
    scope.update_all(read_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
    render turbo_stream: [
      turbo_stream.replace("organizer_alerts", partial: "organizer/dashboard/alerts",
                                               locals: { alerts: OrganizerAlerts.new(current_user) }),
      turbo_stream.replace("notifications_unread_count", partial: "unread_count",
                                                         locals: { unread: current_user.unread_notifications_count })
    ]
  end

  # The pop-up's forms (popover=1) get turbo streams; the page's X (page=1) too, so the page stays where it was;
  # anything else, such as the page's "Mark all as read", goes back to the page so it shows the change.
  def mark_read(scope)
    scope.update_all(read_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
    streams = read_streams
    return render(turbo_stream: streams) if streams

    redirect_to notifications_path(filter: page_filter, locale: params[:locale])
  end

  def read_streams
    return unless request.format.turbo_stream?
    return popover_streams if params[:popover].present?

    page_streams if params[:page].present?
  end

  def page_filter = ("unread" if params[:filter] == "unread")

  def page_locals
    unread = current_user.unread_notifications_count
    scope = current_user.notifications
    scope = scope.unread if page_filter
    { notifications: scope.preload(subject: :event).order(created_at: :desc).limit(PAGE_LIMIT).to_a,
      unread: unread, filter: page_filter }
  end

  # The page's box and the bell's count, both after the change.
  def page_streams
    page = page_locals
    [turbo_stream.replace("notifications_page", partial: "page", locals: page),
     turbo_stream.replace("notifications_unread_count", partial: "unread_count", locals: { unread: page[:unread] })]
  end

  def popover_locals
    unread = current_user.notifications.unread
    { notifications: unread.preload(subject: :event).order(created_at: :desc).limit(POPOVER_LIMIT),
      more: [unread.count - POPOVER_LIMIT, 0].max }
  end

  # The pop-up's inside and the bell's count, both after the change.
  def popover_streams
    [turbo_stream.update("notifications_popover", partial: "popover_body", locals: popover_locals),
     turbo_stream.replace("notifications_unread_count", partial: "unread_count",
                                                        locals: { unread: current_user.unread_notifications_count })]
  end
end
