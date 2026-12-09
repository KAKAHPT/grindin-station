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

    fresh = time >= Deck::FRESH_FOR.ago
    text =
      if time.to_date == Time.zone.today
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

  # "Last updated from Moxfield: 9 Dec 2026, 15:42" in green (fresh) or orange.
  def deck_last_updated(time)
    return "" if time.blank?

    fresh = time >= Deck::FRESH_FOR.ago
    tag.span(t("decks.last_updated", date: l(time, format: "%-d %b %Y, %H:%M")),
             class: fresh ? "deck-fresh" : "deck-stale", data: { deck_updated: fresh ? "fresh" : "stale" })
  end

  def commander_art_urls(snapshot)
    Array(snapshot["commander_scryfall_ids"]).map do |id|
      "https://cards.scryfall.io/art_crop/front/#{id[0]}/#{id[1]}/#{id}.jpg"
    end
  end
end
