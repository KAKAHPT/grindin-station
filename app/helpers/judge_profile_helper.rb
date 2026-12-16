# frozen_string_literal: true

# The judge profile (2026-12-09): how a judge is described on the account card and the profile.
module JudgeProfileHelper
  # "Certified judge · Judge Foundry Level 2", "Certified judge · Level 1" (programme Other) or "Community judge".
  def judge_type_line(user)
    kind = t("judges.kinds.#{user.judge_kind || 'community'}")
    return kind unless user.judge_kind == "certified"

    programme = t("judges.programmes.#{user.judge_programme}") unless user.judge_programme.in?([nil, "other"])
    detail = [programme, user.judge_level].compact.join(" ")
    detail.empty? ? kind : "#{kind} · #{detail}"
  end

  # The ruling times' marks in the head card, as the player's medals: a stopwatch (average), an hourglass (longest),
  # a clock with a plus (extra time given). Fine lines in currentColor.
  JUDGE_RULING_SHAPES = {
    average: [[:circle, { cx: 12, cy: 13, r: 8 }], [:path, { d: "M12 9v4l2.5 2.5M10 2.5h4M12 2.5V5" }]],
    longest: [[:path, { d: "M7 3h10M7 21h10M8 3v3l4 6-4 6v3M16 3v3l-4 6 4 6v3" }]],
    extra_time: [[:circle, { cx: 11, cy: 13, r: 7.5 }], [:path, { d: "M11 9.5V13l2.2 2.2M19 2.5v5M16.5 5h5" }]]
  }.freeze

  def judge_ruling_icon(key, css)
    shapes = JUDGE_RULING_SHAPES.fetch(key).map { |name, attrs| tag.public_send(name, **attrs) }
    tag.svg(safe_join(shapes), viewBox: "0 0 24 24", fill: "none", stroke: "currentColor", "stroke-width": "1.8",
                               "stroke-linecap": "round", "stroke-linejoin": "round", class: css,
                               "aria-hidden": "true")
  end

  # A penalty's part of all the penalties given, for its bar: "64%"; "0%" with none.
  def judge_penalty_share(count, total)
    total.to_i.positive? ? "#{(count * 100.0 / total).round}%" : "0%"
  end

  # A ruling or a sum of rulings: "9h 20m", "2m 37s", "24m", "37s"; "–" with none.
  def ruling_time(seconds)
    seconds = seconds.to_i
    return "–" unless seconds.positive?

    hours, rest = seconds.divmod(3600)
    minutes, secs = rest.divmod(60)
    return format("%<h>dh %<m>02dm", h: hours, m: minutes) if hours.positive?
    return "#{minutes}m" if minutes.positive? && secs.zero?

    minutes.positive? ? "#{minutes}m #{secs}s" : "#{secs}s"
  end
end
