# frozen_string_literal: true

# Organizer mode's dashboard (option C2): the short state on each Up next card and the step that comes next; Up next's
# Calendar and Week views (option A, 2026-12-15). The events table's own words are OrganizerDashboardTableHelper.
module OrganizerDashboardHelper
  # States in which the event is being played: the card shows "In play" with a dot and the clock.
  LIVE_STATES = %w[swiss single_elimination play closing finals].freeze

  def dashboard_state_label(event)
    return t("organizer.dashboard.in_play") if LIVE_STATES.include?(event.state)

    t("organizer.dashboard.state.#{event.state}")
  end

  # What the organizer does next (registration_closed differs: a tournament starts its swiss, a league its play).
  def dashboard_next_step(event)
    key = event.state
    key = "#{key}_#{event.is_a?(League) ? 'league' : 'tournament'}" if key == "registration_closed"
    t("organizer.dashboard.next.#{key}")
  end

  # "14/32 players" with a player limit, "9 players" without one.
  def dashboard_players(enrolled, max)
    if max.finite?
      t("organizer.dashboard.players_of", count: enrolled, max: max)
    else
      t("organizer.dashboard.players", count: enrolled)
    end
  end

  # Up next's views (owner's option A, 2026-12-15): List · Calendar · Week, each with its icon.
  UP_NEXT_VIEWS = { "list" => "list", "calendar" => "calendar-blank", "week" => "calendar-dots" }.freeze
  UP_NEXT_WEEKS = %i[earlier this_week next_week later no_date].freeze

  # Week: the events under earlier (before this Monday, still not finished), this week, next week, later and no date,
  # each group keeping the list's order. Weeks start on Monday.
  def up_next_weeks(events, today = Time.zone.today)
    monday = today.beginning_of_week(:monday)
    groups = events.group_by { |event| up_next_week(event.start_time&.to_date, monday) }
    UP_NEXT_WEEKS.filter_map { |week| [week, groups[week]] if groups[week] }
  end

  # The Week group of a date, given this week's Monday.
  def up_next_week(date, monday)
    return :no_date unless date
    return :earlier if date < monday
    return :this_week if date < monday + 7
    return :next_week if date < monday + 14

    :later
  end

  # Calendar: the first days of the months it can show, from this month or the first event's, whichever is earlier, to
  # the last event's or this month.
  def up_next_months(events, today = Time.zone.today)
    dates = events.filter_map { |event| event.start_time&.to_date }
    month = [today, *dates].min.beginning_of_month
    last = [today, *dates].max.beginning_of_month
    months = []
    while month <= last
      months << month
      month = month.next_month
    end
    months
  end

  # A month as weeks of seven places from Monday: its dates, nil for the places before the 1st and after the last day.
  def up_next_month_grid(month)
    days = Array.new((month.wday + 6) % 7) + (month..month.end_of_month).to_a
    days.each_slice(7).map { |week| week + Array.new(7 - week.size) }
  end

  # The weekday letters over the Calendar, Monday first ("MON", "SEG", "LUN").
  def up_next_weekdays = t("date.abbr_day_names").rotate(1).map { |name| name.delete(".").first(3).upcase }

  # What happened (owner, 2026-12-13): the icon per kind and the line's words.
  ACTIVITY_ICONS = { registered: "user-plus", waitlisted: "user-list", dropped: "user-minus",
                     round_started: "play", round_closed: "check", results: "cards" }.freeze

  def activity_icon(item) = icon(ACTIVITY_ICONS.fetch(item.kind))

  def activity_text(item)
    key = item.kind == :results && item.league? ? :results_league : item.kind
    t("organizer.activity.kinds.#{key}", count: item.count, round: item.round)
  end

  # A short time for a line: now, "2 min", "1 h", "2 d".
  def activity_ago(time)
    seconds = (Time.current - time).to_i
    return t("organizer.activity.ago.now") if seconds < 60
    return t("organizer.activity.ago.minutes", count: seconds / 60) if seconds < 3600
    return t("organizer.activity.ago.hours", count: seconds / 3600) if seconds < 86_400

    t("organizer.activity.ago.days", count: seconds / 86_400)
  end

  def activity_path(event) = event.is_a?(League) ? organizer_league_path(event) : organizer_tournament_path(event)

  # The road sign before an alert (owner, 2026-12-10): a red warning triangle with "!" when it waits for a decision,
  # a blue information sign with "i" otherwise.
  def alert_sign(urgent)
    kind = urgent ? "warning" : "info"
    tag.svg(alert_sign_shape(urgent), viewBox: "0 0 24 24", class: "oa-sign oa-sign-#{kind}",
                                      data: { alert_sign: kind }, "aria-hidden": "true")
  end

  def alert_sign_shape(urgent)
    unless urgent
      return tag.rect(x: 2.5, y: 2.5, width: 19, height: 19, rx: 3.5, class: "oa-sign-edge") +
             tag.text("i", x: 12, y: 17.4, class: "oa-sign-mark")
    end

    tag.path(d: "M12 2.6 22.4 20.6H1.6Z", class: "oa-sign-edge") +
      tag.path(d: "M12 7.4 18.2 18.2H5.8Z", class: "oa-sign-face") +
      tag.text("!", x: 12, y: 17.3, class: "oa-sign-mark")
  end
end
