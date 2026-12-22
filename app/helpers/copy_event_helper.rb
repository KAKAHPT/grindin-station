# frozen_string_literal: true

# A new event form that is a copy of another event (Events::Copy, ?from=).
module CopyEventHelper
  # The event the form was filled in from (the organizer's own), or nil.
  def copied_event(event)
    return if event.persisted? || params[:from].blank?

    @copied_event ||= current_user.event_organizer&.events&.find_by(id: params[:from], type: event.type)
  end

  # The form's picture: its own, or the copied event's until another is chosen.
  def form_cover_url(event)
    shown = event.cover.attached? && event.cover.blob.persisted? ? event : copied_event(event)
    ticket_banner(shown, size: 800) if shown&.cover&.attached?
  end
end
