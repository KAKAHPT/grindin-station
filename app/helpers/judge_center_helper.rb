# frozen_string_literal: true

# The Judge Center serves tournaments and leagues: a tournament's is its own page and names tables by number, a
# league's is a tab of the league page and names each game's table by the game ("Game 12"), as the league pages do.
module JudgeCenterHelper
  def judge_menu_id(pod, prefix = nil) = [prefix, "judge_menu", pod.id].compact.join("_")

  def judge_center_path_for(event, **)
    return organizer_league_path(event, tab: "judge", **) if event.is_a?(League)

    organizer_tournament_judge_calls_path(event, **)
  end

  # Where a staff window (penalty, penalties, decklist) leads back to: the tournament's roster, or the league
  # desk's Players tab (a league has no roster address of its own).
  def staff_roster_path(event)
    return organizer_league_path(event, tab: "players") if event.is_a?(League)

    organizer_tournament_event_participants_path(event, layout: "application")
  end

  # The Judge Center tools' pages (2026-12-12), for a tournament or a league.
  def judge_sheet_path_for(event, participant, **) = judge_tool_path(:judge_sheet, event, participant, **)
  def table_sheet_path_for(event, pod, **) = judge_tool_path(:table_sheet, event, pod, **)

  def infraction_document_path_for(event)
    public_send(:"organizer_#{judge_scope(event)}_infraction_document_path", event)
  end

  # The players of these infractions by the names the event shows (an infraction keeps the player, not the entry).
  def infraction_names(event, infractions)
    entries = event.event_participants.where(player_id: infractions.map(&:player_id)).includes(player: :user)
    infractions.to_h { |infraction| [infraction.player_id, infraction.player.name] }
      .merge(entries.to_h { |participant| [participant.player_id, participant.name] })
  end

  # What a call was about, how long the judge took and the extra time given.
  def judge_call_facts(log, call)
    took = log.took(call)
    given = t("organizer.judge_calls.time_given", time: doc_t("minutes", count: call.time_given)) if call.time_given
    [*doc_reason(log, call).presence, (t("organizer.judge_calls.call_took", time: doc_minutes(took)) if took), given]
      .compact
  end

  def new_deck_check_path_for(event, **)
    public_send(:"new_organizer_#{judge_scope(event)}_deck_check_path", event, **)
  end

  def judge_table_name(pod)
    return pod.round.display_name if pod.round.is_a?(LeagueGameRound)

    t("organizer.judge_calls.table", number: pod.number)
  end

  # "Watching table 4", or a league's game by its number.
  def judge_watching_words(pod)
    return t("organizer.judge_marks.at_game", number: pod.round.number) if pod.round.is_a?(LeagueGameRound)

    t("organizer.judge_marks.at_table", number: pod.number)
  end

  # Minutes and seconds since then, as the page's own clock goes on writing them (call_clock_controller.js).
  def clock_since(time)
    seconds = (Time.current - time).to_i.clamp(0..)
    "#{seconds / 60}:#{(seconds % 60).to_s.rjust(2, '0')}"
  end

  # Whole minutes to a moment (before, when there is something to say of it) or since it (after), in words that go on
  # by themselves (minutes_clock_controller.js). before and after: keys with zero, one and other.
  def minutes_clock(at, after:, before: nil)
    minutes = ((at - Time.current) / 60).ceil
    words = before && at.future? ? before : after
    tag.span(t(words, count: minutes.abs),
             data: { controller: "minutes-clock", minutes_clock_at_value: at.iso8601,
                     minutes_clock_before_value: (t(before) if before), minutes_clock_after_value: t(after) })
  end

  # Who a note or a deck check is about: the player, else the table (the numbers kept, the table may be gone).
  def judge_note_subject(item)
    return item.event_participant.name if item.event_participant

    item.pod ? judge_table_name(item.pod) : t("organizer.judge_calls.table", number: item.table_number)
  end

  # Where and by whom: "Round 2 · Table 4 · Ana" (a league game: "Game 12 · Ana"), parts left out when unknown.
  def judge_note_where(item)
    [*judge_note_place(item), item.user&.display_name || t("organizer.judge_tools.removed_user")].join(" · ")
  end

  # A league game is its own place ("Game 12"); a cut table goes by the cut's name ("Top 16"), not a round number.
  def judge_note_place(item)
    round = item.pod&.round
    return [judge_table_name(item.pod)] if round.is_a?(LeagueGameRound)

    [judge_note_round(item, round), (t("organizer.judge_calls.table", number: item.table_number) if item.table_number)]
      .compact
  end

  private

  def judge_note_round(item, round)
    return round.display_name.presence if round.is_a?(SingleEliminationRound)

    t("organizer.judge_tools.round", number: item.round_number) if item.round_number
  end

  def judge_tool_path(name, event, *, **) = public_send(:"organizer_#{judge_scope(event)}_#{name}_path", event, *, **)
  def judge_scope(event) = event.is_a?(League) ? "league" : "tournament"
end
