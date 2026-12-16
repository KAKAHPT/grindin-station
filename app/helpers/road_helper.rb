# frozen_string_literal: true

# Road to the cEDH European Championship (module road, 2026-12-16): the logo, the pick's deadline and the line the
# Road to Euro page shows for a qualifier.
module RoadHelper
  include MyEventsHelper # my_ordinal: "2nd" / "2.º"

  LOGO = "road/cedh-euro-logo.webp"
  LOGO_RATIO = 954.0 / 900

  # The championship's logo at `size` pixels wide, its height kept (900 × 954), always with both set.
  def road_logo(size, **)
    image_tag(LOGO, width: size, height: (size * LOGO_RATIO).round, alt: "", **)
  end

  # The day the holders must be picked by, "Wednesday 23 Dec" in the locale; nil when no deadline runs.
  def road_deadline(event)
    event.road_due_at && l(event.road_due_at.to_date, format: "%A %-d %b")
  end

  # A player with their final place when it is known: "Ana Lopes (2nd)".
  def road_named(entry)
    name = tag.b(entry.player.name)
    entry.final_position ? safe_join([name, " (#{my_ordinal(entry.final_position)})"]) : name
  end

  # "Won by X · the tickets went to Y (2nd) and Z (3rd)"; the winner only when known, "no ticket given yet"
  # before any holder.
  def road_holders_line(event)
    winner = event.event_participants.includes(player: :user).find_by(final_position: 1)
    safe_join([winner && t("road.line.won_by_html", name: tag.b(winner.player.name)), road_went_to(event)].compact,
              " · ")
  end

  # "the tickets went to Y (2nd) and Z (3rd)", or "no ticket given yet".
  def road_went_to(event)
    holders = event.road_tickets.includes(event_participant: { player: :user }).map(&:event_participant)
    return t("road.line.none_yet") if holders.empty?

    t("road.line.went_to_html", names: to_sentence(holders.map { |entry| road_named(entry) }))
  end

  # The holders card's options: "3rd · Name" for a player with a final place, the name alone otherwise.
  def road_choice_options(event)
    Road::Tickets.choices(event).map do |entry|
      label = entry.final_position ? "#{my_ordinal(entry.final_position)} · #{entry.player.name}" : entry.player.name
      [label, entry.id]
    end
  end

  # Who was passed over by Grindin's pick because they already held a ticket: "Rui Costa (1st)".
  def road_passed_over(event)
    entries =
      event.event_participants.where(id: event.road_passed_over_ids).includes(player: :user)
        .sort_by { |entry| entry.final_position || Float::INFINITY }
    to_sentence(entries.map { |entry| road_named(entry) })
  end
end
