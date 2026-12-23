# frozen_string_literal: true

# Road to the cEDH European Championship (module road, 2026-12-16): the logo, the pick's deadline and the line the
# Road to Euro page shows for a qualifier.
module RoadHelper
  include MyEventsHelper # my_ordinal: "2nd" / "2.º"

  LOGO = "road/cedh-euro-logo.webp"
  LOGO_RATIO = 954.0 / 900
  # The championship's own site and Discord (owner, 2026-12-16): everything about the Euro is there.
  EURO_SITE = "https://www.cedheurope.com/"
  EURO_DISCORD = "https://discord.gg/sjkjRVrYu4"
  # Days either side of today in which a day and month cannot be read as another year's.
  ROAD_SAME_YEAR = 330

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

  # A qualifier's day on its line: "6 Feb", with the year only when it is most of a year away; "Date TBA" with no day.
  def road_day(event)
    return tag.time(t("play.events.date_tba")) if event.date_tba || event.start_time.nil?

    day = event.start_time.to_date
    near = (day - Date.current).abs < ROAD_SAME_YEAR
    tag.time(near ? l(day, format: "%-d %b") : road_date(event), datetime: day.iso8601)
  end

  # "64 players" once played, "41/64 registered" while to come.
  def road_players(event, players, played:)
    played ? t("road.page.players", count: players) : road_registered(event, players)
  end

  # The commanders a player used, "Kraum, Ludevic's Opus + Tymna the Weaver"; nil without any, or while an event not
  # finished here keeps them to itself.
  def road_commanders(event, entry)
    return unless event.finished? || event.show_commanders_in_standings

    Road::Board.names(entry).join(" + ").presence
  end

  def road_date(event)
    if event.date_tba || event.start_time.nil?
      t("play.events.date_tba")
    else
      l(event.start_time.to_date, format: "%-d %b %Y")
    end
  end

  def road_registered(event, players)
    max = event.maximum_participants
    return t("road.page.registered_open", count: players) if max.infinite?

    t("road.page.registered", count: players, max: max)
  end

  # The flag of a country code, never boxed; nil without one.
  def road_flag(code)
    tag.span(country_flag(code), class: "rd-flag", title: country_name(code)) if code.present?
  end

  # A holder's name; with a public profile also the link to it and, unless told not to, the @handle.
  def road_player(entry, handle: true)
    user = entry.player.user
    name = [tag.b(entry.player.name)]
    return name.first unless euro_public_profile?(user)

    name << tag.small("@#{user.handle}") if handle
    link_to(safe_join(name, " "), profile_path(user.handle), class: "rd-qname")
  end

  # The page's two tabs with their counts, keeping the country.
  def road_tabs(open, board)
    { "events" => board.events_count, "qualified" => board.qualified_count }.map do |name, count|
      path = road_path(tab: (name unless name == "events"), country: board.country)
      link_to path, class: ("on" if name == open), "aria-current": ("page" if name == open),
                    data: { keep_scroll: true, in_place: true } do
        safe_join([t("road.page.tabs.#{name}"), tag.span(count)], " ")
      end
    end
  end

  # Who was passed over by Grindin's pick because they already held a ticket: "Rui Costa (1st)".
  def road_passed_over(event)
    entries =
      event.event_participants.where(id: event.road_passed_over_ids).includes(player: :user)
        .sort_by { |entry| entry.final_position || Float::INFINITY }
    to_sentence(entries.map { |entry| road_named(entry) })
  end

  # A listed qualifier's mark on its event ticket's cover, under the share button: the logo (22 px) and ×N side by side
  # in one glass capsule (owner's option C, 2026-12-17). Nil for any other event and while the module is off, so the
  # ticket stays as it was.
  def road_ticket_mark(event)
    road_mark(event.road_ticket_count) if road_card?(event)
  end

  # The same mark on a circuit card's banner (owner, 2026-12-17): the tickets of the circuit's listed qualifiers
  # (Circuits::CardFacts). Nil without any and while the module is off.
  def road_circuit_mark(count)
    road_mark(count) if Features.on?(:road) && count.positive?
  end

  def road_mark(count)
    tag.span(class: "rd-x rd-x-cov", data: { road_mark: true }) do
      safe_join([road_logo(22), tag.b("×#{count}", "aria-hidden": true),
                 tag.span(t("road.mark.title", count: count), class: "sr-only")])
    end
  end

  # Whether a tournament page shows the Road card: the module on and the tournament a listed qualifier.
  def road_card?(event) = Features.on?(:road) && event.road_listed?

  # The list a site admin's Take off / Put back comes back to: Played or not, and the country filter.
  def road_admin_back = Road.back_params(params)

  # The Road card's "after the end": finished, or its last day gone by without being played here (as the Road page's
  # Played).
  def road_ended?(event) = event.road_over?

  # A holder's chip on the tournament's Road card: the ticket, the name and the place when known.
  def road_holder_chip(entry)
    place = entry.final_position && " #{my_ordinal(entry.final_position)}"
    tag.span(safe_join([icon("ticket", class: "w-4 h-4"), tag.b(entry.player.name), place].compact), class: "rd-tk")
  end
end
