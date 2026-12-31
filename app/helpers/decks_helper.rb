# frozen_string_literal: true

# Drawing a Moxfield deck: mana symbols (local copies of Scryfall's), the update date in green (brought over in the
# last 7 days) or orange (older), and the commanders' art.
module DecksHelper
  MANA = %w[W U B R G C].freeze

  def mana_symbols(color_identity)
    letters = color_identity.to_s.chars & MANA
    letters = ["C"] if letters.empty?
    tag.span(class: "deck-pips") do
      safe_join(letters.map { |letter| image_tag("mana/#{letter}.svg", alt: letter, class: "deck-pip", size: 18) })
    end
  end

  # "Updated today, 15:42" or "Updated 3 Aug 2026 · 4 months ago"; green while fresh, orange after.
  def deck_updated(time)
    return "" if time.blank?

    time = deck_time(time)
    fresh = time >= Deck::FRESH_FOR.ago
    text =
      if time.to_date == Time.zone_default.today
        t("decks.updated_today", time: l(time, format: "%H:%M"))
      else
        t("decks.updated_on", date: l(time.to_date, format: "%-d %b %Y"), ago: time_ago_in_words(time))
      end
    tag.span(text, class: fresh ? "deck-fresh" : "deck-stale", data: { deck_updated: fresh ? "fresh" : "stale" })
  end

  # "4CP · Kraum, Ludevic's Opus / Tymna the Weaver" in the registration select; a deck being imported shows its link.
  def deck_label(deck)
    return t("decks.importing_label", link: deck.url.delete_prefix("https://")) unless deck.ready?

    [deck.name, Array(deck.data["commanders"]).join(" / ").presence].compact.join(" · ")
  end

  # "Creatures 15 · Instants 31 · …" in Moxfield::GROUPS order.
  def deck_group_counts(cards)
    totals = Array(cards).each_with_object(Hash.new(0)) { |card, sums| sums[card["group"]] += card["quantity"].to_i }
    safe_join(Moxfield::GROUPS.filter_map do |group|
      "#{t("decks.groups.#{group}")} #{totals[group]}" if totals[group].positive?
    end, " · ")
  end

  # [[group, rows], …] in Moxfield::GROUPS order, empty groups left out.
  def deck_groups(cards)
    rows = Array(cards).group_by { |card| card["group"] }
    Moxfield::GROUPS.filter_map { |group| [group, rows[group]] if rows[group].present? }
  end

  # The Judge Center's deck check: the same groups by name, the commanders first and the sideboard last (they are cards
  # of the deck too).
  def deck_check_groups(data)
    commanders = Array(data["commanders"]).map { |name| { "name" => name, "quantity" => 1 } }
    groups = deck_groups(data["cards"]).map { |group, rows| [t("decks.groups.#{group}"), rows] }
    [[t("organizer.judge_tools.check.commanders"), commanders], *groups,
     [t("organizer.judge_tools.check.sideboard"), Array(data["sideboard"])]].reject { |_, rows| rows.empty? }
  end

  def cards_in(rows) = rows.sum { |row| row["quantity"].to_i }

  # Names the ticks of one check on the judge's device: this copy of the deck, at this table.
  def deck_check_key(participant, pod) = [participant.id, participant.deck_snapshot_at.to_i, pod&.id].compact.join(":")

  # The site's hours, also when drawn by a job started from an event's page, which runs in the event's zone.
  def deck_time(time) = time.in_time_zone(Time.zone_default)

  # "Last updated from Moxfield: 9 Dec 2026, 15:42" in green (fresh) or orange.
  def deck_last_updated(time)
    return "" if time.blank?

    time = deck_time(time)
    fresh = time >= Deck::FRESH_FOR.ago
    tag.span(t("decks.last_updated", date: l(time, format: "%-d %b %Y, %H:%M")),
             class: fresh ? "deck-fresh" : "deck-stale", data: { deck_updated: fresh ? "fresh" : "stale" })
  end

  # My decks' card views (2026-12-09). Pictures and symbols are Scryfall's, hotlinked like the commander arts.
  def deck_card_image_url(row)
    id = row["scryfall_id"].to_s[Moxfield::Client::SCRYFALL_ID] or return nil
    "https://cards.scryfall.io/normal/front/#{id[0]}/#{id[1]}/#{id}.jpg"
  end

  def deck_mana_cost(cost, big: false)
    symbols = cost.to_s.scan(Moxfield::Client::MANA_SYMBOL)
    return "" if symbols.empty?

    tag.span(class: "dk-cost") { safe_join(symbols.map { |symbol| deck_mana_symbol(symbol[1..-2], big: big) }) }
  end

  def deck_mana_symbol(symbol, big: false)
    url = "https://svgs.scryfall.io/card-symbols/#{symbol.delete('/')}.svg"
    image_tag(url, alt: "{#{symbol}}", class: big ? "dk-ms dk-ms-big" : "dk-ms", loading: "lazy")
  end

  # A card's picture in the views (its name in a card-shaped box when an older deck has no picture yet).
  def deck_card_picture(card)
    url = deck_card_image_url(card)
    name = card["name"].to_s
    return tag.div(name, class: "dk-noimg", title: name) unless url

    image_tag(url, alt: name, title: name, loading: "lazy", data: { deck_card: true })
  end

  # The cards in Moxfield's order inside each group: mana value, then name (unknown values last).
  def deck_cards_sorted(cards)
    Array(cards).sort_by { |card| [card["cmc"].is_a?(Numeric) ? card["cmc"] : 99, card["name"].to_s] }
  end

  def deck_copies(cards) = Array(cards).sum { |card| card["quantity"].to_i }

  # Eight columns, mana value 0 to 6 and 7 or more; lands and cards without a known value are left out.
  def deck_mana_value_columns(cards)
    spells = deck_spells(cards)
    (0..7).map { |value| spells.select { |card| value < 7 ? card["cmc"].floor == value : card["cmc"] >= 7 } }
  end

  # Every copy counts; lands and unknown values are left out. nil when nothing is left.
  def deck_average_mana_value(cards)
    spells = deck_spells(cards)
    copies = deck_copies(spells)
    return nil if copies.zero?

    number_with_precision(spells.sum { |card| card["cmc"] * card["quantity"].to_i }.fdiv(copies), precision: 2)
  end

  # The cards that are not lands and have a known mana value.
  def deck_spells(cards) = Array(cards).reject { |card| card["group"] == "Land" || !card["cmc"].is_a?(Numeric) }

  # Decks brought over before 2026-12-09 have names only: a Refresh brings the pictures and costs.
  def deck_cards_need_refresh?(cards) = Array(cards).any? { |card| card["scryfall_id"].blank? }

  def commander_art_urls(snapshot)
    Array(snapshot["commander_scryfall_ids"]).map do |id|
      "https://cards.scryfall.io/art_crop/front/#{id[0]}/#{id[1]}/#{id}.jpg"
    end
  end
end
