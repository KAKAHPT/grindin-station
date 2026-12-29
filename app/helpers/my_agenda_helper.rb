# frozen_string_literal: true

# The phone's list of /my-events (my_events/_agenda): one line per event under its month, and the same list as text to
# send to a friend.
module MyAgendaHelper
  # "Registered for 9 events", under the page's title: the ones still to play, never the waiting list's.
  def my_events_registered(count) = (t("my_events.registered", count: count) if count.positive?)

  # [["January 2027", events], …] in the order given, the year only when it is not this one; the events without a date
  # last, under Date to be announced.
  def my_agenda_months(events)
    undated, dated = events.partition(&:date_tba)
    months = dated.chunk { |event| event.start_time.to_date.beginning_of_month }
    groups = months.map { |month, of_month| [my_agenda_month(month), of_month] }
    undated.any? ? [*groups, [t("play.events.date_tba"), undated]] : groups
  end

  # "10:00, Lisboa"; a league has no hour ("League, Coimbra").
  def my_agenda_line(event)
    [my_agenda_hour(event), my_city(event)].compact.join(", ")
  end

  # "3-1-0, Lisboa": the record of an event already played.
  def my_agenda_past_line(event, result) = [(my_event_record(result) if result), my_city(event)].compact.join(", ")

  # What the end of a line says; nil leaves the arrow.
  def my_agenda_end(event, participant, past: false, result: nil)
    if past
      my_event_place(result) if result&.position
    elsif participant
      my_agenda_standing(participant) || (my_agenda_deck(event) if my_decklist_missing?(event, participant))
    end
  end

  def my_agenda_running_line(event, state, started)
    return t("my_events.not_started") unless started

    event.is_a?(Tournament) ? my_table_line(event, state) : t("my_events.kind.league")
  end

  # Share: the coming events as plain text (the date, the name and the link of each), for the phone's own share sheet.
  def my_agenda_share(events)
    text = events.map { |event| my_agenda_text(event) }.join("\n\n")
    tag.button(safe_join([tag.span(t("share.button")), tag.span(t("my_events.share_copied"))]),
               type: "button", class: "ag-share", "aria-label": t("my_events.share"),
               data: { controller: "agenda-share", action: "agenda-share#share", agenda_share: true,
                       agenda_share_text_value: text })
  end

  private

  def my_agenda_hour(event)
    return t("my_events.kind.league") if event.is_a?(League)

    event_time(event, event.start_time, "%H:%M") unless event.date_tba
  end

  def my_agenda_month(date)
    l(date, format: date.year == Time.zone.today.year ? "%B" : "%B %Y").upcase_first
  end

  # Out of the event, or on its waiting list.
  def my_agenda_standing(participant)
    if participant.dropped?
      my_agenda_note("dropped", t("my_events.dropped"))
    elsif participant.waitlisted?
      my_agenda_note("wait", t("play.events.you_are_waitlisted", position: participant.waitlist_position))
    end
  end

  def my_agenda_note(kind, text) = tag.span(text, class: "ag-note", data: { agenda_note: kind })

  def my_agenda_deck(event)
    link_to(t("my_events.add_decklist"), "#{ticket_href(event)}#you", class: "ag-todo", data: { agenda_todo: true })
  end

  def my_agenda_text(event)
    [event_date(event, "%a %-d %b"), my_agenda_line(event).presence].compact.join(", ") +
      "\n#{event.name}\n#{request.base_url}#{ticket_href(event)}"
  end
end
