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

  # The judge view's line under the name: the type, their country when the line above does not say it, the languages,
  # and whether they are available.
  def judge_profile_line(user)
    country = user.judge_country unless user.judge_country == user.country
    [judge_type_line(user), (country_name(country) if country.present?), user.judge_languages.presence,
     (t("profiles.judge.available").upcase_first if user.judge_available?)].compact.join(" · ")
  end

  # The marks of the judge's three figures: a calendar, a star, a raised hand. Fine lines in currentColor.
  JUDGE_FIGURE_SHAPES = {
    events: [[:rect, { x: 4, y: 5, width: 16, height: 15, rx: 2 }], [:path, { d: "M8 3v4M16 3v4M4 10h16" }]],
    head_judge: [[:path, { d: "M12 4l2.4 5 5.6.7-4.1 3.8 1.1 5.5-5-2.8-5 2.8 1.1-5.5L4 9.7 9.6 9z" }]],
    calls: [[:path, { d: "M8 13V6a1.5 1.5 0 0 1 3 0v5V4.5a1.5 1.5 0 0 1 3 0V11V6a1.5 1.5 0 0 1 3 0v8" \
                         "a6 6 0 0 1-6 6c-3 0-4.5-1.5-6-4l-1.5-2.5a1.5 1.5 0 0 1 2.5-1.5z" }]]
  }.freeze

  def judge_figure_icon(key, css)
    shapes = JUDGE_FIGURE_SHAPES.fetch(key).map { |name, attrs| tag.public_send(name, **attrs) }
    tag.svg(safe_join(shapes), viewBox: "0 0 24 24", fill: "none", stroke: "currentColor", "stroke-width": "1.8",
                               "stroke-linecap": "round", "stroke-linejoin": "round", class: css,
                               "aria-hidden": "true")
  end

  # The judge's record as sentences, [[key, text], ...]; what is zero is left out. The last two are read from the
  # audit, kept 12 months, and say so.
  def judge_facts(user, record)
    counts = { tournaments: record.tournaments_count, leagues: record.leagues_count,
               organizers: record.organizers_count, largest: record.largest_event,
               corrected: record.results_corrected, rounds_closed: record.rounds_closed }
    facts = counts.select { |_, count| count.to_i.positive? }
    judge_dates(user, record) + facts.map { |key, count| [key, judge_fact(key, count, record)] }
  end

  def judge_dates(user, record)
    since = l(record.since, format: t("profiles.judge.since_format")) if record.since
    [([:verified, t("profiles.judge.verified", date: l(user.judge_verified_at.to_date))] if user.judge_verified_at),
     ([:since, t("profiles.judge.since", date: since)] if since)].compact
  end

  # "8 tournaments (cEDH 5, Modern 3)" when it was not all cEDH; "2 organizers (Portugal, Spain)".
  def judge_fact(key, count, record)
    more =
      case key
      when :tournaments then judge_plays(record.plays)
      when :organizers then record.countries.keys.map { |code| country_name(code) }
      end
    [t("profiles.judge.facts.#{key}", count: count), ("(#{more.join(', ')})" if more.present?)].compact.join(" ")
  end

  def judge_plays(plays)
    plays.map { |play, count| "#{play_label(play)} #{count}" } unless plays.keys == ["multiplayer"]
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
