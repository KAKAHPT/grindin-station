# frozen_string_literal: true

# What the Stream Kit's pages need before their first question to the server, as JSON in a data attribute.
module StreamKitHelper
  # The page inside OBS. state: a state to show and stay on (the settings page's preview), instead of asking.
  def stream_live_boot(state: nil)
    { words: stream_kit_words("live"), scenes: StreamKit::Scenes.for_page, mana: stream_mana,
      mark: render("shared/mark"),
      state: state, sample: state.present?,
      urls: ({ state: stream_live_state_path, ping: stream_live_ping_path } if state.nil?) }.compact.to_json
  end

  def stream_dock_boot
    { words: t("stream_kit.dock"), live: t("stream_kit.live"), mark: render("shared/mark"), base: stream_dock_path,
      site: request.host_with_port, countries: Event.country_codes.index_with { |code| country_name(code) },
      sponsors_max: StreamKit::Sponsor::MAX, now: stream_kit_words("live.starting_now") }.to_json
  end

  # The one-page guide in the reader's language (public/guides; a changed guide needs a new number: public/ is kept a
  # year in the browser).
  def stream_kit_guide_path = "/guides/stream-kit-#{I18n.locale}-1.pdf"

  # { en: {…}, pt: {…}, es: {…} }: the stream speaks the language of its settings, whatever the page's.
  def stream_kit_words(part) = StreamKit::LANGUAGES.index_with { |locale| t("stream_kit.#{part}", locale: locale) }

  # Admin → Stream Kit: "Round 4, table 2 on stream, screen: table, OBS 33.0.1".
  def stream_report_line(context) # rubocop:disable Metrics/MethodLength
    parts =
      %w[round table screen].filter_map do |key|
        t("stream_kit.admin.line.#{key}", value: context[key]) if context[key]
      end
    parts << (if context["obs_on"]
                t("stream_kit.admin.line.obs",
                  value: context["obs"])
              else
                t("stream_kit.admin.line.obs_off")
              end)
    parts.join(", ")
  end

  def stream_kit_use(kit)
    return [t("stream_kit.admin.on_now"), kit.event&.name].compact.join(" · ") if kit.obs_on?
    return t("stream_kit.admin.never") unless kit.obs_seen_at

    t("stream_kit.admin.last", time: time_ago_in_words(kit.obs_seen_at))
  end

  # The line on the registration box of an event whose organizer has the kit.
  def may_be_streamed?(event)
    Features.on?(:stream_kit) && event.multiplayer? &&
      StreamKit::Kit.active.exists?(event_organizer_id: event.event_organizer_id)
  end

  def stream_mana = StreamKit::Facts::COLOURS.index_with { |colour| asset_path("mana/#{colour}.svg") }
end
