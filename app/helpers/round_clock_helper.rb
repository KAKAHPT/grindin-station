# frozen_string_literal: true

# The round's time left, only the time (owner, 2026-12-13): the banner above My table on a computer, beside the player
# search on a phone. The same round-timer clock as the pairings had (red at 00:00), nil while no round runs.
module RoundClockHelper
  def round_clock(round, place, extra = nil)
    return unless round&.started? && round.finished_at.nil?

    tag.span(clock_text(round.started_at, round.duration&.to_i),
             class: ["round-clock tabular", extra],
             aria: { label: t("play.round_clock", number: round.number) },
             data: { round_clock: place, controller: "round-timer",
                     round_timer_round_time_value: round.duration.to_i,
                     round_timer_started_at_value: round.started_at.iso8601 })
  end
end
