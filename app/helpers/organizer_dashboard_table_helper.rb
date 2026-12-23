# frozen_string_literal: true

# The events table of Organizer mode's dashboard (owner's option A of the TopDeck-like panel, 2026-12-16): each row's
# state group and words, the next step, the short date, the town, the players, and the circuits card's state and period.
module OrganizerDashboardTableHelper
  # The table's columns the organizer can hide (Columns); the name always shows.
  TABLE_COLUMNS = %i[date kind state registered].freeze
  # How many events show before See all (owner, 2026-12-23).
  TABLE_SHOWN = 5

  # The table's state groups (State filter): in play, registration open, registration closed (and a league closed or
  # closing for the cut), draft; behind Archived, finished and canceled.
  def dashboard_state_group(event)
    return "live" if OrganizerDashboardHelper::LIVE_STATES.include?(event.state)
    return "open" if event.state == "registration_open"
    return "closed" if %w[registration_closed closed].include?(event.state)

    event.state # draft, finished, canceled
  end

  # The table's state in words ("Registration open", "In play · Round 3": the round once one is published).
  def dashboard_state_text(event)
    group = dashboard_state_group(event)
    group = event.state if group == "closed" # a tournament's registration closed, a league closed for the cut
    text = t("organizer.dashboard.table.states.#{group}")
    round = event.try(:latest_published_round_number) if group == "live" && event.is_a?(Tournament)
    round ? "#{text} · #{t('organizer.dashboard.table.round', number: round)}" : text
  end

  # The event's next step, the first line of its ⋯ menu: "Close registration", "Go to rounds" while it is played;
  # finished ones "See results".
  def dashboard_table_next(event)
    return t("organizer.dashboard.table.next.done") if %w[finished canceled].include?(event.state)

    key = event.state
    key = "#{key}_#{event.is_a?(League) ? 'league' : 'tournament'}" if key == "registration_closed"
    t("organizer.dashboard.table.next.#{key}")
  end

  # Where the next step is dealt with: a tournament in play has its rounds, anything else its organizer page.
  def dashboard_next_path(event)
    return organizer_tournament_rounds_path(event) if event.is_a?(Tournament) && dashboard_state_group(event) == "live"

    dashboard_event_path(event)
  end

  # The event's organizer page (desk).
  def dashboard_event_path(event)
    event.is_a?(League) ? organizer_league_path(event) : organizer_tournament_path(event)
  end

  # Today where the event is played.
  def event_today(start) = Time.current.in_time_zone(start.time_zone).to_date

  # The day and the hour, short (owner, 2026-12-23): ["2 Jan", "10:00"], ["Today", "09:00"], or a span alone,
  # ["20 – 21 Feb", nil]. The year shows only when the day is far from today; "No date yet" while it is to be
  # announced or unset.
  def dashboard_when(event)
    start = event.start_time
    return [t("organizer.dashboard.no_date"), nil] if start.nil? || event.date_tba

    first = start.to_date
    last = event.end_time&.to_date || first
    today = event_today(start)
    return [dashboard_span(first, last, today), nil] if last > first

    [first == today ? t("organizer.dashboard.table.today") : dashboard_day(first, today), l(start, format: "%H:%M")]
  end

  def dashboard_day(day, today)
    l(day, format: dashboard_near?(day, today) ? "%-d %b" : "%-d %b %Y").delete(".")
  end

  def dashboard_span(first, last, today)
    return dashboard_days(first, last) unless dashboard_near?(first, today) && dashboard_near?(last, today)

    same_month = first.beginning_of_month == last.beginning_of_month
    "#{l(first, format: same_month ? '%-d' : '%-d %b')} – #{l(last, format: '%-d %b')}".delete(".")
  end

  # Close enough for its day and month to mean one date only.
  def dashboard_near?(day, today) = day.between?(today - 6.months, today + 11.months)

  # Two days on one line, the year once when both share it: "5 Jan – 28 Feb 2027", "28 Dec 2026 – 3 Jan 2027".
  def dashboard_days(first, last)
    start = l(first, format: first.year == last.year ? "%-d %b" : "%-d %b %Y")
    "#{start} – #{l(last, format: '%-d %b %Y')}".delete(".")
  end

  # The place beside the name: the town of the address, or nothing (online leagues).
  def dashboard_place(event) = event.address.to_s.split(",").last.to_s.strip.presence

  # "14/32" with a player limit, "9" without one; the waiting list beside it.
  def dashboard_registered(enrolled, event)
    max = event.maximum_participants
    max.finite? ? "#{enrolled}/#{max}" : enrolled.to_s
  end

  # A circuit's state from its period: upcoming, running or over; nil without dates or dated events.
  def dashboard_circuit_state(circuit, today = Time.zone.today)
    first, last = circuit.period
    return unless first && last
    return "upcoming" if today < first.to_date
    return "over" if today > last.to_date

    "running"
  end

  # A circuit's period on one line: "31 Jan – 30 Nov 2026".
  def dashboard_circuit_dates(circuit)
    first, last = circuit.period
    return t("organizer.dashboard.no_date") unless first && last

    dashboard_days(first.to_date, last.to_date)
  end

  # The new event form filled in from this one (Events::Copy).
  def copy_event_path(event)
    event.is_a?(League) ? new_organizer_league_path(from: event.id) : new_organizer_tournament_path(from: event.id)
  end

  # The public page of an event, as the banner's Actions menu opens it.
  def dashboard_public_path(event) = event.is_a?(League) ? league_path(event.slug) : play_event_path(event.slug)
end
