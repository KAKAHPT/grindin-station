# frozen_string_literal: true

# The first block of the organizer's Overview tab: where the event stands and the button of what comes next.
module OrganizerNextStepHelper
  # The states that say something nobody could guess under their title (owner, 2026-12-24).
  NEXT_WITH_HINT = %w[draft unpublished finished].freeze

  # Where the event stands, the first thing on the Overview, with the button of the next step, as { title:, hint:,
  # action: } (action only for a role that may do it; files: whether they see the files to export); nil for a
  # canceled event.
  def overview_next_step(tournament, manager:, files:)
    return if tournament.canceled?

    state = overview_next_state(tournament)
    hint = NEXT_WITH_HINT.include?(state) && (files || state != "finished")
    { title: overview_next_title(tournament, state), hint: (t("organizer.overview.next.#{state}.hint") if hint),
      action: overview_next_action(tournament, manager) }
  end

  # A round ready and not published yet (the first one, right after the start) is what comes next.
  def overview_next_state(tournament)
    unpublished = tournament.ongoing? && !tournament.rounds.max_by(&:number)&.published?
    unpublished ? "unpublished" : tournament.state
  end

  # "Opens 20 Mar, 18:00" while the registration's opening time is still to come; left open past the event's end, it
  # takes nobody any more (Event#registration_over?), so it does not say open.
  def overview_next_title(tournament, state)
    return event_opens_label(tournament) if state == "registration_open" && tournament.registration_waiting?
    return t("organizer.overview.next.registration_over") if tournament.registration_over?

    t("organizer.overview.next.#{state}.title")
  end

  def overview_next_action(tournament, manager)
    if tournament.finished?
      return link_to(t("organizer.overview.next.finished.action"), play_standings_path(tournament.slug),
                     target: "_blank", rel: "noopener", class: button_classes(:secondary, size: :sm))
    end
    next_state = tournament_next_state(tournament)
    return overview_state_button(tournament, next_state) if next_state && manager

    rounds = rounds_tab_path(tournament)
    link_to(t("organizer.overview.next.rounds"), rounds, class: button_classes(:primary, size: :sm)) if rounds
  end

  def overview_state_button(tournament, next_state)
    button_to(transition_for(state: next_state), organizer_tournament_path(tournament),
              method: :patch, params: { tournament: { state: next_state } },
              data: { turbo_confirm: state_confirm(tournament, next_state) },
              class: button_classes(:primary, size: :sm))
  end
end
