# frozen_string_literal: true

module Play
  # The Metagame tab of a finished tournament (/t/:slug/metagame): the commanders, the players of the cut and the most
  # played cards (?tab=commanders|top|cards). A player's public decklist opens in the My decks card views (frame
  # "deck_cards"). Tournaments only; 404 before the end.
  class MetagameController < BaseController
    include MetagameList

    # The frozen copy as the My decks card views read a deck (decks/_cards: id, name, data).
    DeckView = Data.define(:id, :name, :data)

    public_actions :show, :deck
    before_action :require_finished_tournament

    def show
      @meta = Metagame.new(current_event)
      load_metagame_list(@meta, search: false)
    end

    def deck
      entry = current_event.event_participants.find_by(id: params[:participant_id])
      return head(:not_found) unless entry && helpers.metagame_deck?(entry)

      render html: helpers.turbo_frame_tag("deck_cards") {
        render_to_string(partial: "decks/cards", locals: { deck: deck_view(entry), owner: false })
      }
    end

    private

    def deck_view(entry)
      snapshot = entry.deck_snapshot
      DeckView.new(id: entry.id, name: snapshot["name"].presence || entry.name, data: snapshot)
    end

    def require_finished_tournament
      head(:not_found) unless current_event.is_a?(Tournament) && current_event.finished?
    end
  end
end
