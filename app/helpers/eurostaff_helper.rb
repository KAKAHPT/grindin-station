# frozen_string_literal: true

# Eurostaff: the words and small pieces of the requests, threads and waiting lists.
module EurostaffHelper
  EURO_STATE_TONES = { "accepted" => "ok", "granted" => "ok", "approved" => "ok", "with_country" => "wait",
                       "with_final" => "wait", "given" => "wait", "sent_back" => "no", "declined" => "no",
                       "replaced" => "no", "released" => "no" }.freeze

  # A request's state as a plain coloured word (never a pill).
  def euro_state_word(state)
    tag.span t("euro.states.#{state}"), class: "eu-state", data: { tone: EURO_STATE_TONES[state], euro_state: state }
  end

  # "since 3 Dec · 8 days"; "since today" on the day itself.
  def euro_since(time)
    days = ((Time.current - time) / 1.day).floor
    return t("eurostaff.since_today") if days.zero?

    t("eurostaff.since", date: l(time.to_date, format: "%-d %b"), count: days)
  end

  # Who holds a request: "Final TO" or "Country TO · Spain (Name)".
  def euro_holder(holder)
    return t("euro.roles.final_to") if holder == :final

    holder ? "#{holder.label} (#{holder.user.name})" : ""
  end

  # A tournament in a request: its name (linked to its public page) and its date.
  def euro_tournament_line(event)
    safe_join(
      [link_to(event.name, event_page_path(event, params[:locale])),
       tag.span(euro_day(event.start_time.to_date), class: "es-dim")], " "
    )
  end

  def euro_flag(code) = tag.span(country_flag(code), class: "eu-flag", title: country_name(code))

  # This person has to deal with it (it is in their waiting list as theirs).
  def euro_mine?(record) = waiting.items.any? { |item| item.mine && item.subject == record }

  # Where a waiting item is dealt with.
  def euro_waiting_path(item)
    case item.kind.to_s
    when /\Aevent_/ then eurostaff_events_path(anchor: "entry-#{item.subject.id}")
    when /\Amore_/ then eurostaff_events_path(anchor: "more-#{item.subject.id}")
    when /\Achange_/ then eurostaff_qualified_path(anchor: "change-#{item.subject.id}")
    when "to_give" then item.mine ? eurostaff_event_give_path(item.subject) : eurostaff_events_path
    else eurostaff_qualified_path
    end
  end

  # A ticket's player: the name always; "Removed player" comes from the account itself.
  def euro_player_name(player) = player&.name || t("accounts.removed_player")

  # A part of the Final's seats as a whole percentage ("25%"), "–" while the Final has no seats.
  def euro_seat_share(tickets, seats) = seats.positive? ? "#{(tickets * 100.0 / seats).round}%" : "–"

  # Paid / Not paid as a plain coloured word. Never on a public page.
  def euro_paid_word(ticket)
    tag.span t(ticket.paid? ? "eurostaff.qualified.paid" : "eurostaff.qualified.not_paid"),
             class: "eu-state", data: { tone: ticket.paid? ? "ok" : "wait", euro_paid: ticket.paid? }
  end

  # Who may take over a ticket of this event: the players of its final standings without a ticket, in order.
  def euro_replacements(entry, live)
    Euro::Chain.placed(entry).includes(player: :user).order(:final_position)
      .reject { |participant| live.include?(participant.player_id) }
  end
end
