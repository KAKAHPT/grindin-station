# frozen_string_literal: true

# The pieces the event ticket (shared/_event_ticket, owner's option C1, 2026-12-13) adds to EventTicketHelper's: the
# state word's tone, the foot's count and the viewer's own mark.
module TicketFootHelper
  include EventZoneHelper

  # Sold out in red, an open registration in green (named on the ticket since it lost its Register button).
  def ticket_state_tone(event, sold)
    return "sold" if sold

    "open" if event.registration_open? && !event.registration_over?
  end

  # "24/32", or "24" without a player limit; with word: "24/32 registered", so the number says what it is (owner,
  # 2026-12-23: the tickets and /events' featured boxes; a circuit's small boxes have no room for it).
  def ticket_count(event, enrolled, word: false)
    max = event.maximum_participants
    limit = max unless max.infinite?
    count = safe_join([tag.b(enrolled), (tag.em("/#{limit}") if limit)].compact)
    return count unless word

    safe_join([count, tag.span(t("events.registered_word", count: limit || enrolled), class: "count-word")], " ")
  end

  # A player in a tournament (not on its waiting list) reads when check-in opens, never when registration opens
  # (owner, 2026-12-21): "Check-in opens 30 Jan, 08:00", while self check-in is on and its time is still to come.
  # The time, or nil. Also the event page's header word (EventsHelper#play_eyebrow).
  CHECK_IN_STATES = %w[registration_open registration_closed].freeze

  def ticket_check_in_at(event)
    return unless event.is_a?(Tournament) && viewer_registrations[event.id] == false

    at = event.check_in_opens_at
    at if event.self_check_in_enabled && CHECK_IN_STATES.include?(event.state) && at&.future?
  end

  def ticket_check_in_line(event)
    text = ticket_check_in_text(event, ticket_check_in_at(event))
    tag.span(text, class: "lp-evr-state", data: { state_line: "check_in", tone: "open" })
  end

  def ticket_check_in_text(event, at)
    t("play.events.state.check_in_opens", at: event_time(event, at, "%-d %b, %H:%M"))
  end

  # "Registered" / "On the waiting list" when the signed-in viewer is in the event, else nil. Not once the event is over
  # (owner, 2026-12-24).
  def ticket_viewer_mark(event)
    return if event.finished? || event.registration_over?

    mine = viewer_registrations
    ticket_registered(mine[event.id]) if mine.key?(event.id)
  end
end
