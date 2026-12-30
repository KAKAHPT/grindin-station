# frozen_string_literal: true

# The /events filter bar and chips (spec M13 D13) over EventTickets#ticket_filters.
module EventFiltersHelper
  EVENT_FILTER_LABELS = { q: :search_chip, play: :format }.freeze

  # The active filters as URL params (the organizer by handle).
  def event_filter_query(filters)
    filters.merge(organizer: filters[:organizer]&.last, near: filters[:near]&.distance).compact
  end

  # Fields for shared/_filter_bar.
  # search: the placeholder; sort: [sorts, locale scope] of the list's Sort by select (events by default);
  # kinds: true adds the Tournaments / Leagues select (/events, while leagues are on).
  def event_filter_fields(filters, options, search: t("events.filters.search"), # rubocop:disable Metrics/AbcSize,Metrics/MethodLength -- one entry per filter
                          sort: [EventTickets::SORTS, "events"], kinds: false)
    sorts, scope = sort
    [
      near_filter_field,
      [:q, :search, search, filters[:q]],
      [:season, :segment, options[:seasons].map { |year| [year.to_s, year.to_s] } + all_option(:all_seasons),
       filters[:season].to_s, t("events.filters.season")],
      [:country, :select, all_option(:all_countries) + options[:countries].map { |code| [country_name(code), code] },
       filters[:country], t("events.filters.country")],
      [:organizer, :select, all_option(:all_organizers) + options[:organizers].map { |_, name, handle| [name, handle] },
       filters[:organizer]&.last, t("events.filters.organizer")],
      (kind_filter_field(filters) if kinds),
      play_filter_field(filters),
      size_filter_field(filters),
      [:sort, :select, sort_options(sorts, scope), known_sort(sorts),
       t("#{scope}.sort.label")]
    ].compact
  end

  # [[label, value]] of a list's sort select, each option read as "Sort by: …" so it is not taken for a filter.
  def sort_options(sorts, scope)
    sorts.map { |sort| ["#{t("#{scope}.sort.label")}: #{t("#{scope}.sort.#{sort}")}", sort] }
  end

  # [[label, value, url without it]] for shared/_filter_chips; base: the params every link keeps (filter, locale);
  # path: the list's path helper (events by default).
  def event_filter_chips(filters, base, path: method(:events_path))
    query = event_filter_query(filters)
    values = event_filter_values(filters)
    %i[near season country organizer play kind players q].select { |key| query.key?(key) }.map do |key|
      label = key == :near ? t("near.title") : t("events.filters.#{EVENT_FILTER_LABELS.fetch(key, key)}")
      kept = key == :near ? without_near(base) : base
      [label, values[key], path.call(**kept, **query.except(key))]
    end
  end

  private

  def all_option(key) = [[t("events.filters.#{key}"), ""]]

  # "20+ players"; nil without a size.
  def size_label(size) = (t("events.filters.at_least", count: size) if size)

  def size_filter_field(filters)
    [:players, :select, all_option(:all_sizes) + EventTickets::SIZES.map { |size| [size_label(size), size] },
     filters[:players], t("events.filters.players")]
  end

  # The Format select; nil while 1v1 is paused (config/features.yml): every event is Commander / cEDH.
  def play_filter_field(filters)
    return unless Features.on?(:one_v_one)

    [:play, :select, all_option(:all_formats) + Event::PLAYS.map { |play| [play_label(play), play] },
     filters[:play], t("events.filters.format")]
  end

  # The Tournaments / Leagues select; nil while leagues are paused (config/features.yml).
  def kind_filter_field(filters)
    return unless Features.on?(:leagues)

    [:kind, :select, all_option(:all_kinds) + EventsController::KINDS.map { |kind| [t("lists.#{kind}.title"), kind] },
     filters[:kind], t("events.filters.kind")]
  end

  # The chip texts of the active filters.
  def event_filter_values(filters) # rubocop:disable Metrics/AbcSize -- one entry per filter
    {
      season: filters[:season].to_s, country: (country_name(filters[:country]) if filters[:country]),
      organizer: filters[:organizer]&.second, q: filters[:q],
      play: (play_label(filters[:play]) if filters[:play]),
      kind: (t("lists.#{filters[:kind]}.title") if filters[:kind]),
      players: size_label(filters[:players]),
      near: (near_distance_label(filters[:near].distance) if filters[:near])
    }
  end
end
