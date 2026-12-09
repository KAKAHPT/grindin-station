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
    text = if time.to_date == Time.zone.today
             t("decks.updated_today", time: l(time, format: "%H:%M"))
           else
             t("decks.updated_on", date: l(time.to_date, format: "%-d %b %Y"), ago: time_ago_in_words(time))
           end
    tag.span(text, class: fresh ? "deck-fresh" : "deck-stale", data: { deck_updated: fresh ? "fresh" : "stale" })
  end

  def commander_art_urls(snapshot)
    Array(snapshot["commander_scryfall_ids"]).map do |id|
      "https://cards.scryfall.io/art_crop/front/#{id[0]}/#{id[1]}/#{id}.jpg"
    end
  end
end
