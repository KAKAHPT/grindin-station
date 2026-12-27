# frozen_string_literal: true

# The pieces of the profile that profile_events_controller also draws: the commanders and the months.
module ProfileBandHelper
  # A commander's card art (partners side by side), or its initials when Scryfall has no card for the name.
  def profile_commander_art(name, art)
    return tag.span(profile_commander_initials(name), class: "pp-art", aria: { hidden: true }) unless art

    tag.span(class: "pp-art", title: art.credit, data: { commander_art: true }) do
      safe_join(art.art_urls.map { |url| image_tag(url, alt: "", loading: "lazy", referrerpolicy: "no-referrer") })
    end
  end

  # A commander name with each partner on its own line.
  def profile_commander_lines(name)
    safe_join(name.split(%r{\s+/\s+}).map { |part| tag.span(part) })
  end

  def profile_commander_initials(name)
    name.split(%r{[\s/+&,]+}).reject(&:empty?).map(&:chr).join.first(2).upcase
  end

  # { name => { urls:, title: } } for the profile script, which redraws the commanders after a filter.
  def profile_commander_arts_json(arts)
    arts.compact.transform_values { |art| { urls: art.art_urls, title: art.credit } }.to_json
  end

  # "2 tournaments · 63% of games won", only the first half without a game.
  def profile_commander_line(count, rate, kind)
    ["#{count} #{t("profiles.nouns.#{kind}", count: count)}",
     ("#{profile_percent(rate)} #{t('profiles.games_won')}" if rate)].compact.join(" · ")
  end

  def profile_months(rows)
    Profiles::Months.of(rows.map { |row| [row.event.start_time.to_date, row.position == 1, row.event.name] })
  end

  # What the script writes when the kind changes: { tournament: { one:, other:, months: }, league: {...}, won: }.
  def profile_words
    %w[tournament league].index_with do |kind|
      { one: t("profiles.nouns.#{kind}.one"), other: t("profiles.nouns.#{kind}.other"),
        months: t("profiles.monthly.title.#{kind}") }
    end.merge(won: t("profiles.games_won"))
  end
end
