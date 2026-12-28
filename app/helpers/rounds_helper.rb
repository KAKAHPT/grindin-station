# frozen_string_literal: true

module RoundsHelper
  LAST_OVERTIME = (99 * 60) + 59 # seconds; a round nobody closed keeps the clock's size

  # Initial text of a round clock, so it is never blank before the JS takes over (controllers/clock_face.js draws the
  # same): mm:ss remaining of the round's length in seconds, then "Extra time 04:59" while a table has some (extra,
  # in seconds) and "Overtime 00:01" counting up (owner, 2026-12-28: only a sign, nothing stops). An untimed round
  # (nil seconds) shows the time played.
  def clock_text(started_at, seconds, extra: 0)
    phase, shown = clock_phase(started_at, seconds, extra: extra)
    return clock_digits(shown) if phase == :round

    tag.span(safe_join([tag.span(clock_word(phase), class: "clk-word"), clock_digits(shown)], " "),
             class: "clk clk-#{phase}")
  end

  # [:round, :extra or :over, the seconds to show].
  def clock_phase(started_at, seconds, extra: 0)
    elapsed = [(Time.current - started_at).floor, 0].max
    return [:round, elapsed] unless seconds

    left = seconds.to_i - elapsed
    return [:round, left] unless left.negative?

    left += extra.to_i
    left.negative? ? [:over, [-left, LAST_OVERTIME].min] : [:extra, left]
  end

  def clock_word(phase) = t(phase == :extra ? "live_counter.extra_time" : "live_counter.overtime")

  def clock_digits(seconds)
    minutes, secs = seconds.divmod(60)
    "#{minutes.to_s.rjust(2, '0')}:#{secs.to_s.rjust(2, '0')}"
  end

  # What a clock on the page needs to say the same by itself, for its controller (round-timer or big-timer).
  def clock_words(controller = "round-timer")
    { "#{controller}-extra-label-value": clock_word(:extra), "#{controller}-over-label-value": clock_word(:over) }
  end

  # How long a closed round took, as m:ss (the organizer clock once the round is closed).
  def finished_clock_text(started_at, finished_at)
    minutes, secs = (finished_at - started_at).floor.divmod(60)
    "#{minutes}:#{secs.to_s.rjust(2, '0')}"
  end
end
