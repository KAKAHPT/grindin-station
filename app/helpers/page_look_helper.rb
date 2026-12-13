# frozen_string_literal: true

# Which of the new look's page groups this page is in (owner, 2026-12-12): "event" (a tournament's or a league's own
# pages), "circuit" or "list" (the event, my events, organizers, decks and rankings lists); nil for every other page.
# The layouts put it on <body data-look>, and the look's rules at the end of application.css key on it. Only colours
# and boxes hang on it, never behaviour. A controller may set @page_look (the Settings' live preview draws an event page
# at an organizer address, owner 2026-12-13).
module PageLookHelper
  EVENT_PAGES = %r{\A/(t|leagues)/[^/]}
  CIRCUIT_PAGES = %r{\A/circuits(/|\z)}
  LIST_PAGES = %r{\A/(events|tournaments|leagues|my-events|organizers|decks|rankings)(/|\z)|\A/o/}

  def page_look
    return @page_look if @page_look # rubocop:disable Rails/HelperInstanceVariable

    path = request.path
    if path.match?(EVENT_PAGES) then "event"
    elsif path.match?(CIRCUIT_PAGES) then "circuit"
    elsif path.match?(LIST_PAGES) then "list"
    end
  end
end
