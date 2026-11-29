# frozen_string_literal: true

# The signed-in user's in-app notices, newest first: the page (all of them) and the bell's pop-up (the unread ones,
# each dismissable; dismissing marks a notice read, it stays on the page).
class NotificationsController < ApplicationController
  POPOVER_LIMIT = 8

  def index
    @notifications = current_user.notifications.preload(subject: :event).order(created_at: :desc).limit(100)
  end

  def popover
    render html: helpers.turbo_frame_tag("notifications_popover", target: "_top") {
      render_to_string(partial: "popover_body", locals: popover_locals)
    }
  end

  def dismiss
    mark_read(current_user.notifications.unread.where(id: params[:id]))
  end

  def mark_all_read
    mark_read(current_user.notifications.unread)
  end

  private

  # The pop-up's forms (popover=1) get turbo streams; anything else, such as the page's "Mark all as read", goes
  # back to the page so it shows the change.
  def mark_read(scope)
    scope.update_all(read_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
    if params[:popover].present? && request.format.turbo_stream?
      render turbo_stream: popover_streams
    else
      redirect_to notifications_path(locale: params[:locale])
    end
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
