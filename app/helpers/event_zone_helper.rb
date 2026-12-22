# frozen_string_literal: true

# An event's hours are its own place's (EventTimes); whoever reads one of an event outside the site's zone is told so:
# "20 Mar, 18:00 (local time, Madrid)".
module EventZoneHelper
  def event_time(event, time, format) = "#{l(time, format: format)}#{event_zone_note(event)}"

  # " (local time, Madrid)", or nil for an event on the site's time.
  def event_zone_note(event) = (" (#{event_zone_words(event)})" unless event.site_zone?)

  def event_zone_words(event) = t("time_zones.local", place: time_zone_place(event.time_zone))

  # "Madrid": the zone's city, in the reader's language where it has another name.
  def time_zone_place(name)
    city = name.split("/").last
    t("time_zones.places.#{city.downcase}", default: city.tr("_", " "))
  end

  # The country's own zones first, then all the others, by city: "Madrid (GMT+01:00)". data-countries: the countries a
  # zone is the main one of (event_zone_controller.js).
  def time_zone_options(event)
    country = event.country.presence || current_user&.country
    own = EventZone.of(country)
    groups = { country_name(country) => own, t("time_zones.all") => (EventZone.all | [event.time_zone]) - own }
    grouped_options_for_select(groups.compact_blank.transform_values { |names| time_zone_choices(names) },
                               event.time_zone)
  end

  private

  def time_zone_choices(names)
    names.map { |name| [time_zone_label(name), name, { data: { countries: EventZone.mains[name]&.join(" ") } }] }
      .sort_by(&:first)
  end

  def time_zone_label(name)
    offset = ActiveSupport::TimeZone[name]&.now&.formatted_offset
    offset ? "#{time_zone_place(name)} (GMT#{offset})" : time_zone_place(name)
  end
end
