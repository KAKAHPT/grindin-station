# frozen_string_literal: true

module ProfilesHelper
  PROFILE_TAG = "inline-flex items-center px-1.5 border border-line-strong rounded text-muted uppercase " \
                "text-[10px] font-semibold tracking-[0.06em] leading-4"
  # The achievement icons (24x24 line paths): trophy for a win, medal for 2nd to 4th, shield for another top cut.
  # Shared by the profile band and the marks before each event's name.
  PROFILE_ACHIEVEMENT_PATHS = {
    win: "M8 21h8M12 17v4M7 4h10v5a5 5 0 0 1-10 0V4Z M7 6H4v2a3 3 0 0 0 3 3M17 6h3v2a3 3 0 0 1-3 3",
    top4: "M12 10a5 5 0 1 0 0 10a5 5 0 1 0 0-10Z m-3.5 .5-3-7.5h4l2.5 5 2.5-5h4l-3 7.5",
    cut: "M12 3 4 7v5c0 5 3.5 8 8 9 4.5-1 8-4 8-9V7l-8-4Z m-3 9 2 2 4-4"
  }.freeze

  # The name linked to the profile when an anonymous visitor could open it (public), else plain text.
  # A person's name linked to their player profile, or to their organizer page when organizer_page is true (the
  # caller decides, with the organizer preloaded, so lists of players never look it up row by row).
  def profile_link(user, label = user&.display_name, organizer_page: false)
    return label unless user&.handle.present? && user.profile_visible_to?(nil)

    path =
      if organizer_page && Features.on?(:organizers)
        organizer_profile_path(user.handle,
                               locale: params[:locale])
      else
        profile_path(user.handle,
                     locale: params[:locale])
      end
    link_to label, path, class: "hover:underline"
  end

  # "Portugal" for "PT"; the code itself for countries without a name here.
  def country_name(code)
    t("profiles.countries.#{code}", default: code)
  end

  COUNTRIES_FIRST = %w[PT ES].freeze

  # "🇵🇹" for "PT": the two regional-indicator letters every system draws as the flag.
  def country_flag(code)
    code.to_s.upcase.chars.map { |letter| (letter.ord + 0x1F1A5).chr(Encoding::UTF_8) }.join
  end

  # The country picker: [["🇵🇹 Portugal", "PT"], …], Portugal and Spain first, then every country (config/locales/
  # countries.*.yml) by name in the page's language. A stored code without a name stays offered, so saving keeps it.
  def country_options(selected = nil)
    codes = t("profiles.countries").keys.map(&:to_s)
    codes << selected if selected.present? && codes.exclude?(selected)
    rest = (codes - COUNTRIES_FIRST).sort_by { |code| I18n.transliterate(country_name(code)) }
    (COUNTRIES_FIRST + rest).map { |code| ["#{country_flag(code)} #{country_name(code)}", code] }
  end

  # "RG" for "Rita Grind".
  def profile_initials(user)
    user.display_name.split.first(2).pluck(0).join.upcase
  end

  # "3rd" in bold ink and " of 32" muted ("3.º de 32" in pt); "–" without a final position.
  def profile_position(row)
    return "–" if row.position.nil?

    rank = t("profiles.rank", ordinal: row.position.ordinalize, position: row.position)
    safe_join([tag.b(rank, class: "font-display font-bold text-ink"),
               tag.span(t("profiles.of_total", total: row.participants), class: "text-muted")], " ")
  end

  # "33%" for 33, "–" for nil (no games or no events).
  def profile_percent(value)
    value.nil? ? "–" : "#{value}%"
  end

  # Whole percent of part in whole, nil when whole is zero.
  def profile_share(part, whole)
    (part * 100.0 / whole).round unless whole.zero?
  end

  # The line icon of an achievement, with its name as the tooltip.
  def profile_achievement_icon(kind, css, title: nil, data: {})
    tag.svg(viewBox: "0 0 24 24", fill: "none", stroke: "currentColor", "stroke-width": "1.8",
            "stroke-linecap": "round", "stroke-linejoin": "round", class: css, data: data,
            role: (title ? "img" : nil), "aria-hidden": (title ? nil : "true")) do
      safe_join([(tag.title(title) if title), tag.path(d: PROFILE_ACHIEVEMENT_PATHS.fetch(kind))].compact)
    end
  end

  # The icon before an event's name, as tall as the row: won it (gold), 2nd to 4th (silver), or another top cut
  # (bronze), the band's achievement icons with a soft glow.
  def profile_achievement_mark(row)
    kind = profile_achievement_kind(row)
    return unless kind

    profile_achievement_icon(kind, "pf-mark pf-mark-#{kind} size-7 shrink-0", title: t("profiles.marks.#{kind}"),
                                                                              data: { achievement_mark: kind })
  end

  # :win (1st), :top4 (2nd to 4th), :cut (another top cut) or nil.
  def profile_achievement_kind(row)
    if row.position == 1 then :win
    elsif row.position&.between?(2, 4) then :top4
    elsif row.made_cut then :cut
    end
  end

  # Grey outlined "Top 4" after the event name when the player made the cut of a known size.
  def profile_cut_tag(row)
    return unless row.made_cut && row.cut_size

    tag.span(t("profiles.top_cut_tag", size: row.cut_size), class: "#{PROFILE_TAG} shrink-0 whitespace-nowrap",
                                                            data: { cut_tag: true })
  end

  # Grey outlined team tag after the name; nothing for a user without a team.
  def profile_team_tag(user)
    return if user.team.blank?

    tag.span(user.team, class: "#{PROFILE_TAG} shrink-0 truncate", data: { team: true })
  end

  # Years with events, newest first.
  def profile_years(rows)
    rows.map { |row| row.event.start_time.year }.uniq.sort.reverse
  end

  # Circuit names of the events, A-Z.
  def profile_seasons(rows)
    rows.filter_map(&:season).uniq.sort
  end

  # The decklist as a link when it is a web address, else as text.
  def decklist_link(url)
    return url unless url.match?(%r{\Ahttps?://}i)

    link_to url.sub(%r{\Ahttps?://}i, "").truncate(40), url, target: "_blank", rel: "noopener nofollow",
                                                             class: "text-ink underline-offset-2 hover:underline"
  end

  # A commander's card art (partners side by side), or its initials when Scryfall has no card for the name.
  def profile_commander_art(name, art, css)
    unless art
      return tag.span(profile_commander_initials(name), class: "#{css} pf-cmd-ini", aria: { hidden: true })
    end

    tag.span(class: css, title: art.credit, data: { commander_art: true }) do
      safe_join(art.art_urls.map { |url| image_tag(url, alt: "", class: "pf-cmd-img", referrerpolicy: "no-referrer") })
    end
  end

  def profile_commander_initials(name)
    name.split(%r{[\s/+&,]+}).reject(&:empty?).map(&:chr).join.first(2).upcase
  end

  # { name => { urls:, title: } } for the profile script, which redraws the commanders after a filter.
  def profile_commander_arts_json(arts)
    arts.compact.transform_values { |art| { urls: art.art_urls, title: art.credit } }.to_json
  end
end
