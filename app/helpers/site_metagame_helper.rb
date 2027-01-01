# frozen_string_literal: true

# The site's Metagame page (site_metagame/show): its figures, its search and its filters.
module SiteMetagameHelper
  # [[key, number, label]] for the figures beside the title; none while nothing is finished.
  def site_metagame_figures(figures)
    return [] if figures[:events].zero?

    figures.map { |key, number| [key, number_with_delimiter(number), t("site_metagame.figures.#{key}", count: number)] }
  end

  # A phone's one sentence: "1,284 decks in 38 tournaments."
  def site_metagame_line(figures)
    t("site_metagame.line", decks: metagame_count(:decks, figures[:decks]),
                            events: metagame_count(:events, figures[:events]))
  end

  # shared/filter_bar fields: the search, then the period, the country and the size in the Filters drawer.
  def site_metagame_fields(site, list)
    [[:q, :search, t("site_metagame.filters.search.#{list.tab}"), list.query],
     [:period, :select, site_metagame_periods(site), site.period, t("site_metagame.filters.period")],
     [:country, :select, site_metagame_countries(site), site.country, t("site_metagame.filters.country")],
     [:size, :select, site_metagame_sizes, site.size, t("site_metagame.filters.size")]]
  end

  def site_metagame_periods(site)
    site.years.map { |year| [year, year] } +
      [[t("site_metagame.periods.recent"), Metagame::Site::RECENT], [t("site_metagame.periods.all"), Metagame::Site::ALL]]
  end

  # [[label, value, url without it]] for what narrows the page (the period only when it is not the one it opens on).
  def site_metagame_chips(site, list)
    site_metagame_narrowed(site).merge(q: list.query).compact.map do |key, value|
      label = key == :q ? t("site_metagame.filters.searched") : t("site_metagame.filters.#{key}")
      [label, value, metagame_page_path(key => nil, all: nil)]
    end
  end

  private

  def site_metagame_narrowed(site)
    { period: (site_metagame_periods(site).rassoc(site.period).first unless site.opening_period?),
      country: (country_name(site.country) if site.country),
      size: (t("site_metagame.filters.size_from", count: site.size) if site.size) }
  end

  def site_metagame_countries(site)
    [[t("site_metagame.filters.all_countries"), ""]] + site.countries.map { |code| [country_name(code), code] }
  end

  def site_metagame_sizes
    [[t("site_metagame.filters.any_size"), ""]] +
      Metagame::Site::SIZES.map { |size| [t("site_metagame.filters.size_from", count: size), size] }
  end
end
