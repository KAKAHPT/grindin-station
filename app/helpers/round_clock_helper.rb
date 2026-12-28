# frozen_string_literal: true

# The round's time left, only the time (owner, 2026-12-13): the banner above My table on a computer, beside the player
# search on a phone. The same round-timer clock as the pairings had (red in overtime), nil while no round runs.
# pod: the viewer's own table, on My table only; its extra time counts too, and follows the table when a judge gives
# some.
module RoundClockHelper
  def round_clock(round, place, extra = nil, pod: nil) # rubocop:disable Metrics/AbcSize -- one tag and its data
    return unless round&.started? && round.finished_at.nil?

    more = pod ? pod.extra_time * 60 : 0
    tag.span(clock_text(round.started_at, round.duration&.to_i, extra: more),
             class: ["round-clock tabular", extra],
             aria: { label: t("play.round_clock", number: round.number) },
             data: { round_clock: place, controller: "round-timer",
                     round_timer_round_time_value: round.duration.to_i,
                     round_timer_extra_value: more, round_timer_follow_value: ("#my_table .mt-clock" if pod),
                     round_timer_started_at_value: round.started_at.iso8601, **clock_words })
  end
end
