# frozen_string_literal: true

# Organizer mode's dashboard (option C2): the short state on each Up next card and the step that comes next.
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
