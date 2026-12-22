# frozen_string_literal: true

# An event as an .ics file, for the phone's or computer's calendar. Hidden events are 404 as their pages are, and so is
# an event whose date is to be announced: the stored date is only an estimate.
class EventCalendarsController < ApplicationController
  include PublicEvent

  allow_unauthenticated_access
  rate_limit to: 120, within: 1.minute, by: -> { request.remote_ip }

  def tournament = send_entry(find_public_event!)

  def league = send_entry(find_public_league!(League, params.expect(:id)))

  private

  def send_entry(event)
    raise ActiveRecord::RecordNotFound if event.date_tba

    response.headers["X-Robots-Tag"] = "noindex"
    send_data helpers.calendar_entry(event).ics, type: "text/calendar; charset=utf-8", disposition: "inline",
                                                 filename: "#{event.slug}.ics"
  end
end
