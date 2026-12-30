# frozen_string_literal: true

# /my-events (J1 for the player's events, C for the staffed ones, the player's part first):
# the small pieces of its rows, live cards and agenda.
module MyEventsHelper
  # A list row says only what its buttons do not (2026-12-08): the waiting-list place or Checked in. Registered
  # and Decklist missing are left out (Drop and Add decklist already tell).
  def my_row_status(participant)
    if participant.waitlisted?
      return my_chip(:wait,
                     t("play.events.you_are_waitlisted",
                       position: participant.waitlist_position))
    end

    my_chip(:ok, t("play.events.checked_in")) if participant.checked_in?
  end

  # The viewer's state over a row's name (2026-12-14): the waiting-list place, Checked in or
  # Registered, then Decklist missing. Nothing for a dropped player (the row says Dropped) or a saved event.
  def my_row_states(event, participant)
    return unless participant&.playing?

    states = [my_row_status(participant) || my_chip(:registered, t("play.events.registered"))]
    states << my_chip(:missing, t("my_events.decklist_missing")) if my_decklist_missing?(event, participant)
    tag.div(safe_join(states), class: "me-sts")
  end

  # The place under an event's name, cut short (2026-12-08): an address without a comma (a league's street) came
  # out whole and broke the rows' columns.
  def my_city(event) = ticket_city(event)&.truncate(24, separator: " ", omission: "…")

  # A list row's second line: the town, and the word League before a league's ("Tournament" stood on
  # nearly every row and said nothing). Nothing for a tournament without a town.
  def my_row_place(event)
    parts = [(t("my_events.kind.league") if event.is_a?(League)), my_city(event)].compact
    tag.small(parts.join(" · ")) if parts.any?
  end

  # A tournament still taking decklists, without the viewer's. Never a league: there the decklist is always optional
  # (players may play without one to swap decks; even the top cut does not require it).
  def my_decklist_missing?(event, participant)
    event.is_a?(Tournament) && participant.decklist.blank? && !event.points_locked? && participant.enrolled?
  end

  # "3rd of 28", gold for a win, white with "Top cut" for a cut; "–" without a final place.
  def my_event_place(row)
    return tag.span("–", class: "me-chip me-chip-plain") unless row&.position

    tone =
      if row.position == 1 then "win"
      elsif row.made_cut then "cut"
      else "plain"
      end
    text = t("my_events.place", place: my_ordinal(row.position), field: row.participants)
    text = t("my_events.place_cut", place: text) if tone == "cut"
    tag.span(text, class: "me-chip me-chip-#{tone}", data: { my_place: tone })
  end

  def my_event_record(row) = row ? "#{row.wins}-#{row.losses}-#{row.draws}" : "–"

  # "Swiss round 3 · Table 7 · Seat 2" for the viewer's table in a running tournament.
  def my_table_line(event, state)
    [event_state_label(event, state&.round&.number), *my_table_and_seat(state)].join(" · ")
  end

  # "12 / 32" with a bar under it, or "41 players" without a limit.
  def my_event_players(event, count)
    max = event.maximum_participants
    return safe_join([tag.b(count), " ", my_players_word(count)]) if max.infinite?

    safe_join([tag.b(count), tag.span(" / #{max}"), tag.span(class: "me-bar") do
      tag.i(style: "width: #{my_fill(count, max)}%")
    end])
  end

  STAFFED_GROUPS = %w[live open closed draft].freeze

  # The staffed events as a phone lists them, [["live", [[event, role], …]], …], without the empty ones.
  def my_staffed_groups(staffed)
    groups = staffed.group_by { |event, _| my_staffed_group(event) }
    STAFFED_GROUPS.filter_map { |group| [group, groups[group]] if groups[group] }
  end

  # A registration left open past its event is closed; a league closed for the cut is still going on.
  def my_staffed_group(event)
    return "closed" if event.registration_over?

    event.state == "closed" ? "live" : my_state_tone(event)
  end

  # What a phone's line adds to its title: the round, the cut, when registration opens. Nil when the title says it all.
  def my_staffed_state(event, group)
    return if event.state == "play"

    label = event_state_label(event, event.latest_published_round_number)
    label unless [t("my_events.staffed_states.#{group}"), t("play.events.state.draft")].include?(label)
  end

  # "Sat 19 Dec, Lisboa"
  def my_staffed_when(event)
    day = event.date_tba ? t("play.events.date_tba") : l(event.start_time, format: "%a %-d %b")
    [day, my_city(event)].compact.join(", ")
  end

  # " · Judge"; an organizer's own events do not say Organizer on every line.
  def my_staffed_role(role)
    return if role == "organizer"

    safe_join([" · ", tag.span(t("organizer.staff.roles.#{role}"), data: { my_role: role })])
  end

  def my_staffed_path(event) = event.is_a?(League) ? organizer_league_path(event) : organizer_tournament_path(event)

  # The kind of state an event is in: live, open, closed or draft.
  def my_state_tone(event)
    case event.state
    when "draft" then "draft"
    when "registration_open" then "open"
    when "registration_closed", "closed" then "closed"
    else "live"
    end
  end

  # A saved circuit's second line: "Next: Porto, Sat 30 Jan" (the event's name when it has no town), or its organizer.
  def my_circuit_line(circuit, event)
    return circuit.event_organizer.name unless event

    t("my_events.circuit_next", event: "#{my_city(event) || event.name}, #{event_date(event, '%a %-d %b')}")
  end

  def my_cover_style(event, size: 320) = "background-image: url('#{ticket_banner(event, size: size)}')"

  private

  def my_table_and_seat(state)
    return [] unless state&.pod

    [t("my_events.table", number: state.pod.number), my_seat_words(state)].compact
  end

  # Nothing for a 1v1 table, whose seats mean nothing and are shown nowhere.
  def my_seat_words(state)
    seat = state.seatings.find { |seating| seating.event_participant_id == state.participant.id }
    t("my_events.seat", number: seat.order) if seat && !state.participant.event.one_v_one?
  end

  def my_fill(count, max) = max.positive? ? [(count * 100.0 / max).round, 100].min : 0

  def my_ordinal(number) = I18n.locale == :en ? number.ordinalize : "#{number}.º"

  def my_players_word(count) = tag.span(t("my_events.players_word", count: count))

  def my_chip(tone, text) = tag.span(text, class: "me-chip me-chip-#{tone}", data: { my_status: tone })
end
