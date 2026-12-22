# frozen_string_literal: true

# The events table of Organizer mode's dashboard (owner's option A of the TopDeck-like panel, 2026-12-16): each row's
# state group and words, the next step, the date on one line, the town, the players, and the circuits card's state
# and period.
module OrganizerDashboardTableHelper
  # The table's columns the organizer can hide (Columns); the name always shows.
  TABLE_COLUMNS = %i[date kind registered state next].freeze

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

  # The table's next step, short (its column says Next step): "Close registration"; finished ones "See results".
  def dashboard_table_next(event)
    return t("organizer.dashboard.table.next.done") if %w[finished canceled].include?(event.state)

    key = event.state
    key = "#{key}_#{event.is_a?(League) ? 'league' : 'tournament'}" if key == "registration_closed"
    t("organizer.dashboard.table.next.#{key}")
  end

  # The event's organizer page (desk).
  def dashboard_event_path(event)
    event.is_a?(League) ? organizer_league_path(event) : organizer_tournament_path(event)
  end

  # The date on one line (owner, 2026-12-16): "12 Dec 2026 · 10:00", or "5 Jan – 28 Feb 2027" for days apart,
  # "28 Dec 2026 – 3 Jan 2027" across two years; "No date yet" while it is to be announced or unset.
  def dashboard_when(event)
    start = event.start_time
    return t("organizer.dashboard.no_date") if start.nil? || event.date_tba

    finish = event.end_time
    return l(start, format: "%-d %b %Y · %H:%M").delete(".") if finish.nil? || finish.to_date <= start.to_date

    dashboard_days(start.to_date, finish.to_date)
  end

  # Two days on one line, the year once when both share it: "5 Jan – 28 Feb 2027", "28 Dec 2026 – 3 Jan 2027".
  def dashboard_days(first, last)
    start = l(first, format: first.year == last.year ? "%-d %b" : "%-d %b %Y")
    "#{start} – #{l(last, format: '%-d %b %Y')}".delete(".")
  end

  # The place under the name: the town of the address, or nothing (online leagues).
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
