# frozen_string_literal: true

# "Add to calendar" on an event's page: the site's .ics on iPhones and computers; on Android the prefilled Google
# Calendar page, as an .ics is only downloaded there.
module CalendarHelper
  include EventZoneHelper

  # Nothing to add before the event is saved and public, without a date, or once it is over.
  def calendar_link?(event)
    return false if !event.persisted? || event.hidden_from_public? || event.date_tba || event.finished?

    event.start_time.present? && event.end_time.present? && event.end_time.future?
  end

  def calendar_link(event, html_class)
    label = t("play.events.add_to_calendar")
    return google_calendar_link(event, label, html_class) if android?

    path = event.is_a?(League) ? :calendar_league_path : :play_calendar_path
    link_to label, public_send(path, event.slug, locale: params[:locale]),
            class: html_class, data: { turbo: false, add_to_calendar: "file" }
  end

  # Beside the .ics on computers, where Google Calendar does not open a file by itself.
  def google_calendar_link(event, label, html_class)
    link_to label, calendar_entry(event).google_url, target: "_blank", rel: "noopener", class: html_class,
                                                     data: { add_to_calendar: "google" }
  end

  def calendar_entry(event)
    url = event.is_a?(League) ? league_url(event.slug) : play_event_url(event.slug)
    Events::CalendarEntry.new(event, url: url, zone_note: event_zone_note(event))
  end

  def android? = request.user_agent.to_s.include?("Android")
end
