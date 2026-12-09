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
