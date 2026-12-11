# frozen_string_literal: true

# Eurostaff: the words and small pieces of the requests, threads and waiting lists.
module EurostaffHelper
  EURO_STATE_TONES = { "accepted" => "ok", "granted" => "ok", "approved" => "ok", "with_country" => "wait",
                       "with_final" => "wait", "given" => "wait", "sent_back" => "no", "declined" => "no" }.freeze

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
end
