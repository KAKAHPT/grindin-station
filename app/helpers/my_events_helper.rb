# frozen_string_literal: true

# /my-events (owner's pick 2026-12-08: J1 for the player's events, C for the staffed ones, the player's part first):
# the small pieces of its rows, live cards and agenda.
module MyEventsHelper
  # A list row says only what its buttons do not (owner, 2026-12-08): the waiting-list place or Checked in. Registered
  # and Decklist missing are left out (Drop and Add decklist already tell).
  def my_row_status(participant)
    if participant.waitlisted?
      return my_chip(:wait,
                     t("play.events.you_are_waitlisted",
                       position: participant.waitlist_position))
    end

    my_chip(:ok, t("play.events.checked_in")) if participant.checked_in?
  end

  # The viewer's state over a row's name (owner's pick A, 2026-12-14): the waiting-list place, Checked in or
  # Registered, then Decklist missing. Nothing for a dropped player (the row says Dropped) or a saved event.
  def my_row_states(event, participant)
    return unless participant&.playing?

    states = [my_row_status(participant) || my_chip(:registered, t("play.events.registered"))]
    states << my_chip(:missing, t("my_events.decklist_missing")) if my_decklist_missing?(event, participant)
    tag.div(safe_join(states), class: "me-sts")
  end

  # The place under an event's name, cut short (owner, 2026-12-08): an address without a comma (a league's street) came
  # out whole and broke the rows' columns.
  def my_city(event) = ticket_city(event)&.truncate(24, separator: " ", omission: "…")

  # A tournament still taking decklists, without the viewer's. Never a league: there the decklist is always optional
  # (owner, 2026-12-09: players may play without one to swap decks; even the top cut does not require it).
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

  # The staffed events grouped by month (soonest first), the ones without an announced date last.
  def my_staffed_months(staffed)
    staffed.group_by { |event, _| event.date_tba ? nil : event.start_time.beginning_of_month.to_date }
      .sort_by { |month, _| month || Date.new(9999) }
  end

  # The colour of an event's state on the staffed agenda: live, open, closed or draft.
  def my_state_tone(event)
    case event.state
    when "draft" then "draft"
    when "registration_open" then "open"
    when "registration_closed", "closed" then "closed"
    else "live"
    end
  end

  def my_month_title(month) = month ? l(month, format: "%B %Y") : t("play.events.date_tba")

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
