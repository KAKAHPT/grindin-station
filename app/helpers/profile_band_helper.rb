# frozen_string_literal: true

# The profile band's pictures and lines: commander card art and win rates, the events-per-month squares, the feats.
module ProfileBandHelper
  # A commander's card art (partners side by side), or its initials when Scryfall has no card for the name.
  def profile_commander_art(name, art, css)
    unless art
      return tag.span(profile_commander_initials(name), class: "#{css} pf-cmd-ini", aria: { hidden: true })
    end

    tag.span(class: css, title: art.credit, data: { commander_art: true }) do
      safe_join(art.art_urls.map { |url| image_tag(url, alt: "", class: "pf-cmd-img", referrerpolicy: "no-referrer") })
    end
  end

  # A commander name with each partner on its own line, so a long pair never gets cut mid-name.
  def profile_commander_lines(name)
    safe_join(name.split(%r{\s+/\s+}).map { |part| tag.span(part, class: "block truncate") })
  end

  def profile_commander_initials(name)
    name.split(%r{[\s/+&,]+}).reject(&:empty?).map(&:chr).join.first(2).upcase
  end

  # { name => { urls:, title: } } for the profile script, which redraws the commanders after a filter.
  def profile_commander_arts_json(arts)
    arts.compact.transform_values { |art| { urls: art.art_urls, title: art.credit } }.to_json
  end

  # The top commander's line: "4 events · 47% wins" with the rate in gold, only the events without a game.
  def profile_commander_main_line(count, rate)
    events = t("profiles.commander_events", count: count)
    return events unless rate

    safe_join([events, " · ", tag.em(t("profiles.commander_win_rate", rate: profile_percent(rate)))])
  end

  # A feat's full name: "4 top cuts in a row"; a milestone still to reach adds what is left, "25 events · 13 to go".
  def profile_feat_name(feat)
    name = t("profiles.feats.#{feat.key.to_s.delete_suffix('_next')}", count: feat.count)
    feat.locked? ? "#{name} · #{t('profiles.feats.to_go', count: feat.left)}" : name
  end

  PROFILE_MONTH_ORDER = { nil => 0, cut: 1, top4: 2, win: 3 }.freeze

  # The 12 months up to the newest event, each with its events as [[kind, event name], ...] (kind :win, :top4,
  # :cut or nil), best last so it sits on top of the month's stack of dots. Empty without events.
  def profile_months(rows)
    by_month = rows.group_by { |row| row.event.start_time.to_date.beginning_of_month }
    last = by_month.keys.max or return []
    (0..11).map { |back| last << (11 - back) }.map { |month| [month, profile_month_events(by_month[month])] }
  end

  def profile_month_events(rows)
    Array(rows).map { |row| [profile_achievement_kind(row), row.event.name] }
      .sort_by { |kind, _name| PROFILE_MONTH_ORDER[kind] }
  end
end
