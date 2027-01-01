# frozen_string_literal: true

# The Metagame pages' lists (metagame/_*): the site's, a circuit's and a finished tournament's.
module MetagameHelper
  # Where a commander's name gives way to its title ("Agent of the Iron Throne" has none).
  TITLE = /,|(?<! of) the | of a /

  PAGE_KEYS = %w[period country size q tab all locale].freeze

  # A finished tournament has the tab (only after the end, with a champion).
  def metagame_tab?(event) = event.is_a?(Tournament) && event.finished?

  # The open page with changes to its query merged in (a nil value drops its key).
  def metagame_page_path(changes = {})
    query = request.query_parameters.slice(*PAGE_KEYS).merge(changes.stringify_keys).compact_blank
    query.any? ? "#{request.path}?#{query.to_query}" : request.path
  end

  # "1,284 decks"
  def metagame_count(key, number)
    t("site_metagame.counts.#{key}", count: number, number: number_with_delimiter(number))
  end

  # The commander's card art (partners side by side): the stored lookup, else Scryfall's named art.
  def metagame_art(name, arts)
    tag.div(class: "mg-art", aria: { hidden: true }) do
      safe_join(metagame_art_urls(name, arts).map do |url|
        image_tag(url, alt: "", loading: "lazy", referrerpolicy: "no-referrer")
      end)
    end
  end

  # The small square picture that starts a row.
  def metagame_picture(urls)
    tag.span(class: "mm-pic", aria: { hidden: true }) do
      safe_join(Array(urls).map do |url|
        image_tag(url, alt: "", loading: "lazy", decoding: "async", referrerpolicy: "no-referrer")
      end)
    end
  end

  def metagame_art_urls(name, arts)
    return [] if name.blank?

    arts[name]&.art_urls.presence || metagame_partners(name).map { |part| metagame_named_art(part) }
  end

  # A card's art alone; asked for by name when its Scryfall id is not known.
  def metagame_card_art(card)
    id = card.scryfall_id.to_s[Moxfield::Client::SCRYFALL_ID]
    return metagame_named_art(card.name) unless id

    "https://cards.scryfall.io/art_crop/front/#{id[0]}/#{id[1]}/#{id}.jpg"
  end

  # The whole name on a computer, each partner's name without the title where there is less room (whole: there too).
  def metagame_commander(name, whole: false)
    short = whole ? name : metagame_short(name)
    tag.span(name, class: "mm-long", data: { meta_name: true }) + tag.span(short, class: "mm-short")
  end

  # The short names more than one of these commanders has ("Atraxa"): those keep their whole names.
  def metagame_same_short(names)
    names.uniq.group_by { |name| metagame_short(name) }.select { |_, all| all.many? }.keys
  end

  # What an empty tab says: none = the text while nothing is finished.
  def metagame_empty(tab, events, none)
    reason = { "cards" => "no_lists", "winners" => "no_winners" }.fetch(tab, "no_commanders")
    t("site_metagame.#{events.zero? ? none : reason}")
  end

  # "Kraum, Ludevic's Opus / Tymna the Weaver" → "Kraum / Tymna"
  def metagame_short(name) = metagame_partners(name).map { |part| part.split(TITLE).first }.join(" / ")

  def metagame_percent(share) = percent(share * 100)

  # Games won out of games played (wins, losses and draws), "–" without a game.
  def metagame_win_rate(wins, losses, draws)
    games = wins + losses + draws
    games.positive? ? metagame_percent(wins.fdiv(games)) : "–"
  end

  # A player's list is theirs to show: only a public one opens.
  def metagame_deck?(entry) = entry.deck_snapshot&.dig("cards").present? && entry.decklist_public?

  private

  def metagame_partners(name) = name.split(%r{\s+/\s+})

  def metagame_named_art(name)
    "https://api.scryfall.com/cards/named?exact=#{CGI.escape(name)}&format=image&version=art_crop"
  end
end
