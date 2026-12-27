# frozen_string_literal: true

module ProfilesHelper
  PROFILE_TAG = "inline-flex items-center px-1.5 border border-line-strong rounded text-muted " \
                "text-[12px] font-semibold tracking-[0.06em] leading-4"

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

  # "3rd of 32" with the place in bold, gold for the first; "–" without a final position.
  def profile_position(row)
    return "–" if row.position.nil?

    place = t("profiles.rank", ordinal: row.position.ordinalize, position: row.position)
    place = tag.b(place, class: ("pp-win" if row.position == 1))
    safe_join([place, t("profiles.of_total", total: row.participants)], " ")
  end

  # "33%" for 33, "–" for nil (no games or no events).
  def profile_percent(value)
    value.nil? ? "–" : percent(value)
  end

  # Whole percent of part in whole, nil when whole is zero.
  def profile_share(part, whole)
    (part * 100.0 / whole).round unless whole.zero?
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

  # A bio of more than a line or two leaves the picture's side and takes the page's width.
  def profile_long_bio?(bio) = bio.length > 120 || bio.include?("\n")

  # The player's organizer page (/o/:handle), or the organizer account they run their events as (User#organizes_as);
  # nil with neither, or when it is off the site.
  def profile_organizer_link(user)
    if Features.on?(:organizers) && organizer_on_site?(user.event_organizer)
      link_to t("profiles.organizer_page"), organizer_profile_path(user.handle, locale: params[:locale]),
              data: { profile_organizer: true }
    elsif organizer_on_site?(user.organizes_as)
      profile_organizes_as_link(user.organizes_as)
    end
  end

  # That organizer's own profile opens while the organizers module is paused.
  def profile_organizes_as_link(organizer)
    return if organizer.user&.handle.blank?

    path = Features.on?(:organizers) ? :organizer_profile_path : :profile_path
    link_to t("profiles.organizes_as", name: organizer.name),
            public_send(path, organizer.user.handle, locale: params[:locale]), data: { profile_organizes_as: true }
  end

  def organizer_on_site?(organizer) = organizer && !organizer.suspended? && !organizer.hidden_by_admin?

  # The decklist as a link when it is a web address, else as text.
  def decklist_link(url)
    return url unless url.match?(%r{\Ahttps?://}i)

    link_to url.sub(%r{\Ahttps?://}i, "").truncate(40), url, target: "_blank", rel: "noopener nofollow"
  end

  # The Follow button's hint: an organizer's followers hear of their new events (Follows::NewEvent).
  def follow_hint(user) = (t("follows.organizer_hint") if user.organizer?)
end
