# frozen_string_literal: true

# The Metagame tab's pictures and figures (play/metagame/show).
module MetagameHelper
  # A finished tournament has the tab (owner, 2026-12-10: only after the end, with a champion).
  def metagame_tab?(event) = event.is_a?(Tournament) && event.finished?

  # The commander's card art behind a box (partners side by side): the stored lookup, else Scryfall's named art.
  def metagame_art(name, arts)
    return tag.div(class: "mg-art mg-art-none") if name.blank?

    urls = arts[name]&.art_urls.presence ||
           name.split(%r{\s+/\s+}).map { |part| "https://api.scryfall.com/cards/named?exact=#{CGI.escape(part)}&format=image&version=art_crop" }
    tag.div(class: "mg-art", aria: { hidden: true }) do
      safe_join(urls.map { |url| image_tag(url, alt: "", loading: "lazy", referrerpolicy: "no-referrer") })
    end
  end

  def metagame_record(entry) = "#{entry.number_of_wins}-#{entry.number_of_losses}-#{entry.number_of_draws}"

  def metagame_percent(share) = "#{(share * 100).round(1).to_s.delete_suffix('.0')}%"

  # Games won out of games played (wins, losses and draws), "–" without a game.
  def metagame_win_rate(wins, losses, draws)
    games = wins + losses + draws
    games.positive? ? metagame_percent(wins.fdiv(games)) : "–"
  end

  # A player whose list is public opens it in the My decks card views (frame "deck_cards"); the others are plain boxes.
  def metagame_player(entry, css, data = {}, &block)
    return tag.div(class: css, data: data, &block) unless metagame_deck?(entry)

    link = { turbo_frame: "deck_cards", deck_cards_open: entry.id, action: "deck-cards#toggle" }
    link_to(play_metagame_deck_path(entry.event.slug, entry, locale: params[:locale]),
            class: "#{css} mg-open", data: link.merge(data), &block)
  end

  def metagame_deck?(entry) = entry.deck_snapshot&.dig("cards").present? && entry.decklist_public?

  def metagame_card_image(card)
    deck_card_image_url("scryfall_id" => card.scryfall_id) ||
      "https://api.scryfall.com/cards/named?exact=#{CGI.escape(card.name)}&format=image&version=normal"
  end
end
