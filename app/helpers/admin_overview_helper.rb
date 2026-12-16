# frozen_string_literal: true

# The admin Overview in the owner's option A (2026-12-16): the Today rows (Admin::Health::Row), the states with a
# coloured dot and the counts that show only when not nought.
module AdminOverviewHelper
  # More rounds than this and the Round column says "N of M" without the squares.
  ROUND_SQUARES_MAX = 16

  # How a count reads in a Today cell: the number in its colour, nought a grey dash.
  HEALTH_TONES = { judge_calls: "text-orange", disputed: "text-danger" }.freeze

  # The Round cell: a league's full tables being played; a tournament's round as squares (played green, the one
  # being played gold, the rest grey) and "2 of 5"; "—" before its first round.
  def admin_health_round(row)
    return t("admin.overview.health.league_tables", count: row.tables_playing) if row.tables_playing
    return "—" unless row.round_number

    safe_join([admin_round_squares_for(row),
               tag.span(t("admin.overview.health.round_of", number: row.round_number, total: admin_round_total(row)),
                        class: "whitespace-nowrap")].compact)
  end

  # The squares alone (nil past ROUND_SQUARES_MAX rounds).
  def admin_round_squares_for(row)
    number = row.round_number
    total = admin_round_total(row)
    return if total > ROUND_SQUARES_MAX

    tag.span(class: "adm-segs", data: { round_squares: true }, "aria-hidden": true) do
      safe_join((1..total).map { |round| tag.i(class: ("done" if round < number) || ("now" if round == number)) })
    end
  end

  # The phone line of the same: "Round 2 of 5", or the league's tables.
  def admin_health_block_round(row)
    return t("admin.overview.health.league_tables", count: row.tables_playing) if row.tables_playing
    return "—" unless row.round_number

    t("admin.overview.health.block_round", number: row.round_number, total: admin_round_total(row))
  end

  def admin_health_count(value, column)
    return tag.span("–", class: "text-muted") unless value.positive?

    tag.span(value, class: HEALTH_TONES[column])
  end

  # The phone's counts: only those above nought, "1 judge call · 2 disputed".
  def admin_health_counts(row)
    parts =
      %i[judge_calls disputed pending review].filter_map do |column|
        count = row.public_send(column)
        next unless count.positive?

        tag.span(t("admin.overview.health.counts.#{column}", count: count), class: HEALTH_TONES[column])
      end
    safe_join(parts, " · ")
  end

  # The Time cell: a tournament round late by N minutes in red, else on time in green; a league or no round, a dash.
  def admin_health_time(row)
    return tag.span("–", class: "text-muted") if row.tables_playing || row.round_number.nil?

    if row.late
      tag.span(t("admin.overview.health.late_by", count: row.late_minutes), class: "adm-st adm-st-late")
    else
      tag.span(t("admin.overview.health.on_time"), class: "adm-st adm-st-ok")
    end
  end

  # An event's state as a word after a dot in its tone (MyEventsHelper#my_state_tone: live, open, closed, draft).
  def admin_state_dot(event)
    tag.span(t("admin.states.#{event.state}"), class: "adm-st adm-st-#{my_state_tone(event)}",
                                               data: { state: event.state })
  end

  # The tone of a tournament state in the Events card's bar.
  STATE_BAR_TONES = {
    draft: "draft", registration_open: "open", registration_closed: "closed", swiss: "live",
    single_elimination: "live", finished: "over", canceled: "canceled"
  }.with_indifferent_access.freeze

  # [[state, count, percent], …] of the tournaments by state, in the enum's order, states with none left out.
  def admin_state_parts(by_state)
    total = by_state.values.sum
    return [] unless total.positive?

    Tournament.states.each_key.filter_map do |state|
      count = by_state[state].to_i
      [state, count, (count * 100.0 / total).round(2)] if count.positive?
    end
  end

  # A Coming up event's name, a link to its organizer page (a paused league's name only: its pages answer 404).
  def admin_upcoming_name(event)
    return event.name if event.is_a?(League) && !Features.on?(:leagues)

    link_to(event.name, [:organizer, event], class: "hover:text-accent")
  end

  # "25 / 32", the seats in grey; without a limit the count alone.
  def admin_upcoming_players(event)
    seats = event.maximum_participants
    return event.event_participants_count.to_s unless seats.finite?

    safe_join([event.event_participants_count, " ", tag.span("/ #{seats.to_i}", class: "text-muted")])
  end

  # The phone block has no column head, so the players say what they are: "6 / 32 players", "6 players".
  def admin_upcoming_players_words(event)
    count = event.event_participants_count
    seats = event.maximum_participants
    text =
      if seats.finite?
        t("admin.overview.upcoming.players_of", count: count, seats: seats.to_i)
      else
        t("admin.overview.upcoming.players_count", count: count)
      end
    tag.span(text, class: "tabular", data: { upcoming_players: true })
  end

  private

  # A reopened or reshaped tournament can play past its plan: never fewer than the round being played.
  def admin_round_total(row) = [row.planned_rounds.to_i, row.round_number].max
end
