# frozen_string_literal: true

# The Overview tab of the organizer tournament page: counters, format and the latest activity.
module OrganizerOverviewHelper
  LATELY_SHOWN = 6
  # The next steps whose hint would only repeat the figures under them.
  NEXT_WITHOUT_HINT = %w[registration_open registration_closed].freeze

  # Overview counters from the loaded participants.
  def tournament_counters(tournament)
    participants = tournament.event_participants
    { enrolled: participants.count(&:counted?), waitlist: participants.count { |p| p.playing? && p.waitlisted? },
      checked_in: participants.count { |p| p.enrolled? && p.checked_in? },
      unpaid: roster_unpaid_count(tournament), no_decklist: roster_no_decklist_count(tournament) }
  end

  # The last events at the tournament: judge calls, enrolments, check-ins and drops, newest first,
  # as [text, time]. Participants come loaded; judge calls take one query (plus their pods).
  def tournament_lately(tournament)
    calls = tournament.judge_calls.includes(:pod).order(created_at: :desc).limit(LATELY_SHOWN).map { |c| call_event(c) }
    (calls + participant_events(tournament.event_participants)).sort_by { |_, time| -time.to_f }.first(LATELY_SHOWN)
  end

  def call_event(call)
    text =
      if call.pod then t("organizer.overview.lately.judge_call_table", table: call.pod.number)
      else t("organizer.overview.lately.judge_call")
      end
    [text, call.created_at]
  end

  def participant_events(participants)
    participants.flat_map do |p|
      [[lately_text(:enrolled, p), p.created_at],
       ([lately_text(:checked_in, p), p.checked_in_at] if p.checked_in_at),
       ([lately_text(:dropped, p), p.dropped_at] if p.dropped? && p.dropped_at)].compact
    end
  end

  def lately_text(kind, participant) = t("organizer.overview.lately.#{kind}", name: participant.name)

  # The Overview's figures, as { count:, of:, label:, note: }: registered (of the seats, with those waiting), checked
  # in, unpaid (not in a free event) and without a decklist.
  def overview_figures(tournament, counters)
    [overview_enrolled(tournament, counters),
     { count: counters[:checked_in], of: counters[:enrolled], label: t("organizer.roster.counters.checked_in") },
     ({ count: counters[:unpaid], label: t("organizer.roster.counters.unpaid") } unless tournament.free?),
     { count: counters[:no_decklist], label: t("organizer.overview.without_decklist") }].compact
  end

  def overview_enrolled(tournament, counters)
    seats = tournament.maximum_participants
    waiting = counters[:waitlist]
    { count: counters[:enrolled], of: (seats.to_i if seats.finite?), label: t("organizer.roster.counters.enrolled"),
      note: (t("organizer.overview.waiting", count: waiting) if waiting.positive?) }
  end

  # The Overview's Format, as [label, value]: a 1v1 event says its game, a multiplayer one its pairing and uneven field.
  def overview_format(tournament)
    facts = overview_rounds(tournament)
    if tournament.one_v_one?
      facts = { game_format: play_label(tournament.play), **facts }
    else
      facts.merge!(overview_pairing(tournament))
    end
    facts.merge!(points: tournament_points_line(tournament), self_report: overview_self_report(tournament),
                 commanders: t("organizer.overview.#{tournament.show_commanders_in_standings ? 'on' : 'off'}"))
    facts.map { |key, value| [t("organizer.overview.#{key}"), value] }
  end

  def overview_pairing(tournament)
    { pairing: t("organizer.pairing_modes.#{tournament.pairing_mode}"), uneven_field: uneven_field_name(tournament) }
  end

  def overview_rounds(tournament)
    structure = tournament_structure(tournament)
    cut = t("organizer.overview.cut_line", size: structure[:cut], minutes: tournament.top_cut_round_minutes)
    { swiss_rounds: t("organizer.overview.swiss_line", count: structure[:swiss], minutes: tournament.round_minutes),
      top_cut: structure[:cut].positive? ? cut : t("organizer.no_cut") }
  end

  def overview_self_report(tournament)
    return t("organizer.overview.off") unless tournament.self_report_enabled

    t("organizer.overview.self_report_on",
      confirmation: t("organizer.overview.confirmation.#{tournament.result_confirmation}"))
  end

  # What the organizer does next, the first thing on the Overview, as { title:, hint:, action: } (action only for a
  # role that may do it); nil for a canceled event.
  def overview_next_step(tournament, manager:)
    state = tournament.state
    return if state == "canceled"

    # A round ready and not published yet (the first one, right after the start) is what comes next.
    state = "unpublished" if tournament.ongoing? && !tournament.rounds.max_by(&:number)&.published?

    { title: t("organizer.overview.next.#{state}.title"),
      hint: (t("organizer.overview.next.#{state}.hint") unless NEXT_WITHOUT_HINT.include?(state)),
      action: overview_next_action(tournament, manager) }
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

  # "7 / 1 / 0 · bye 7"
  def tournament_points_line(tournament)
    t("organizer.overview.points_line", win: tournament.points_win, draw: tournament.points_draw,
                                        loss: tournament.points_loss, bye: tournament.points_bye)
  end
end
