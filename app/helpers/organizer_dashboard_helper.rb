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
end
