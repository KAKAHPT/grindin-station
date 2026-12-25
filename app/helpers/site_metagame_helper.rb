# frozen_string_literal: true

# The site's Metagame page (site_metagame/show): its filters, the change chip and the colour symbols.
module SiteMetagameHelper
  PODIUM = 3
  BOXES = 6
  CARDS = 10
  MORE_CARDS = 50
  COLOURS = 8
  MOVE_TONES = { 1 => "up", 0 => "eq", -1 => "dn" }.freeze
  MOVE_MARKS = { "up" => "▲", "dn" => "▼" }.freeze

  # shared/filter_bar fields: the period as buttons, then country and size.
  def site_metagame_fields(site)
    [[:period, :segment, site_metagame_periods(site), site.period, t("site_metagame.filters.period")],
     [:country, :select, site_metagame_countries(site), site.country, t("site_metagame.filters.country")],
     [:size, :select, site_metagame_sizes, site.size, t("site_metagame.filters.size")]]
  end

  def site_metagame_periods(site)
    site.years.map { |year| [year, year] } +
      [[t("site_metagame.periods.recent"), Metagame::Site::RECENT], [t("site_metagame.periods.all"), Metagame::Site::ALL]]
  end

  def site_metagame_countries(site)
    [[t("site_metagame.filters.all_countries"), ""]] + site.countries.map { |code| [country_name(code), code] }
  end

  def site_metagame_sizes
    [[t("site_metagame.filters.any_size"), ""]] +
      Metagame::Site::SIZES.map { |size| [t("site_metagame.filters.size_from", count: size), size] }
  end

  def site_metagame_period(site)
    { Metagame::Site::RECENT => t("site_metagame.periods.recent"),
      Metagame::Site::ALL => t("site_metagame.periods.all") }.fetch(site.period, site.period)
  end

  # The share's change since the period before, in points: ▲ 1.2, ▼ 0.8 or –; nothing without a period before.
  def site_metagame_move(move, css = nil)
    return "" if move.nil?

    points = (move * 100).round(1)
    tone = MOVE_TONES[points <=> 0]
    text = points.zero? ? "–" : "#{MOVE_MARKS[tone]} #{percent(points.abs).delete_suffix('%')}"
    tag.span(text, class: ["sm-mv sm-#{tone}", css], title: t("site_metagame.commanders.move_title"),
                   data: { meta_move: tone })
  end

  # The commanders' colours as the real mana symbols; nothing while the colours are not known.
  def site_metagame_pips(colors)
    return "" if colors.blank?

    tag.span(class: "sm-pips") { safe_join(colors.map { |color| deck_mana_symbol(color) }) }
  end

  def site_metagame_cut(row) = metagame_percent(row.cut.fdiv(row.decks))

  # A card's art alone (the tile's background); the whole card when its Scryfall id is not known.
  def site_metagame_card_art(card)
    id = card.scryfall_id.to_s[Moxfield::Client::SCRYFALL_ID]
    return "https://cards.scryfall.io/art_crop/front/#{id[0]}/#{id[1]}/#{id}.jpg" if id

    "https://api.scryfall.com/cards/named?exact=#{CGI.escape(card.name)}&format=image&version=art_crop"
  end
end
