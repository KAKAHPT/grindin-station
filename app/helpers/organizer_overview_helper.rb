# frozen_string_literal: true

# The Overview tab of the organizer tournament page: counters, format and the latest activity.
module OrganizerOverviewHelper
  LATELY_SHOWN = 6

  # Overview counters from the loaded participants.
  def tournament_counters(tournament)
    participants = tournament.event_participants
    { enrolled: tournament.players_count, playing: tournament.playing_participants_count,
      waitlist: participants.count { |p| p.playing? && p.waitlisted? },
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
     { count: counters[:checked_in], of: counters[:playing], label: t("organizer.roster.counters.checked_in") },
     ({ count: counters[:unpaid], label: t("organizer.roster.counters.unpaid") } unless tournament.free?),
     { count: counters[:no_decklist], label: t("organizer.overview.without_decklist") }].compact
  end

  def overview_enrolled(tournament, counters)
    seats = tournament.maximum_participants
    waiting = counters[:waitlist]
    { count: counters[:enrolled], of: (seats.to_i if seats.finite?), label: t("organizer.roster.counters.enrolled"),
      note: (t("organizer.overview.waiting", count: waiting) if waiting.positive?) }
  end

  # The Overview's Format, as [label, value]: the game, and for a multiplayer event its pairing and uneven field.
  def overview_format(tournament)
    facts = { game_format: play_label(tournament.play), **overview_rounds(tournament) }
    facts.merge!(overview_pairing(tournament)) unless tournament.one_v_one?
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
    { swiss_rounds: overview_swiss(tournament, structure[:swiss]),
      top_cut: structure[:cut].positive? ? cut : t("organizer.no_cut") }
  end

  # "5 × 75 min" before the first round, then "2 of 5 played · 75 min" (it stood on the banner until 2026-12-24).
  def overview_swiss(tournament, count)
    rounds = tournament.rounds
    played = rounds.count { |round| round.is_a?(SwissRound) && round.finished_at.present? } if rounds.any?
    t("organizer.overview.#{played ? 'swiss_played' : 'swiss_line'}", played: played, count: count,
                                                                      minutes: tournament.round_minutes)
  end

  def overview_self_report(tournament)
    return t("organizer.overview.off") unless tournament.self_report_enabled

    t("organizer.overview.self_report_on",
      confirmation: t("organizer.overview.confirmation.#{tournament.result_confirmation}"))
  end

  # "7 / 1 / 0 · bye 7"
  def tournament_points_line(tournament)
    t("organizer.overview.points_line", win: tournament.points_win, draw: tournament.points_draw,
                                        loss: tournament.points_loss, bye: tournament.points_bye)
  end
end
