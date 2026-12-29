# frozen_string_literal: true

# The organizer's circuit page on a phone: its sections are pages of the Menu button, one at a time (?tab=). A
# computer shows them all, one under the other, with the bar of shortcuts.
module CircuitDeskHelper
  CIRCUIT_TAB_ICONS = { "requests" => "swap", "events" => "calendar-check", "points" => "medal", "final" => "trophy",
                        "standings" => "ranking", "settings" => "gear" }.freeze

  # The sections in the page's order; the final only for a circuit that ends in one.
  def circuit_desk_sections(final:)
    (CIRCUIT_TAB_ICONS.keys - (final ? [] : ["final"])).index_with do |id|
      id == "final" ? t("organizer.circuits.final.nav") : t("organizer.circuits.page.nav.#{id}")
    end
  end

  def circuit_desk_tabs(circuit, sections, open:, counts: {})
    sections.map do |id, label|
      { label: label, icon: CIRCUIT_TAB_ICONS[id], active: id == open, path: circuit_desk_path(circuit, id),
        badge: counts[id]&.nonzero?, badge_class: ["co-count", ("co-count-wait" if id == "requests")] }
    end
  end

  # Events is the page's own address.
  def circuit_desk_path(circuit, tab) = organizer_circuit_path(circuit, tab: (tab unless tab == "events"))

  # A section's classes: on a phone only the open one shows.
  def circuit_section_class(id, open) = class_names("col-span-full co-sec", "co-wide": id != open)

  # The phone's lists, each with its events: still to come by day, finished from the latest, canceled last.
  def circuit_event_groups(events)
    by_day = events.sort_by { |event| event.start_time || Time.zone.at(0) }
    canceled, live = by_day.partition(&:canceled?)
    finished, upcoming = live.partition(&:finished?)
    groups = { "upcoming" => upcoming, "finished" => finished.reverse, "canceled" => canceled.reverse }
    groups.reject { |_, list| list.empty? }
  end
end
