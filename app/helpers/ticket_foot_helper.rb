# frozen_string_literal: true

# The pieces the event ticket (shared/_event_ticket, owner's option C1, 2026-12-13) adds to EventTicketHelper's: the
# state word's tone, the foot's count and the viewer's own mark.
module TicketFootHelper
  # Sold out in red, an open registration in green (named on the ticket since it lost its Register button).
  def ticket_state_tone(event, sold)
    return "sold" if sold

    "open" if event.registration_open?
  end

  # "24/32", or "24" without a player limit.
  def ticket_count(event, enrolled)
    max = event.maximum_participants
    safe_join([tag.b(enrolled), (tag.em("/#{max}") unless max.infinite?)].compact)
  end

  # "Registered" / "On the waiting list" when the signed-in viewer is in the event, else nil.
  def ticket_viewer_mark(event)
    mine = viewer_registrations
    ticket_registered(mine[event.id]) if mine.key?(event.id)
  end
end
