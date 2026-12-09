# frozen_string_literal: true

# My decks (/decks, 2026-12-09): the player's Moxfield decks, brought over in the background by Moxfield::ImportJob.
# Free for every signed-in player. Adds and refreshes are limited per player so nobody can fill the site-wide queue;
# every refusal by a limit counts towards a temporary block (Moxfield::Guard, owner 2026-12-09).
class DecksController < ApplicationController
  before_action :refuse_blocked, only: %i[create refresh]
  rate_limit to: Deck::IMPORTS_PER_MINUTE, within: 1.minute, only: %i[create refresh], by: -> { current_user.id },
             with: -> { too_many }

  before_action :set_deck, only: %i[refresh destroy preview cards]

  def index
    @decks = current_user.decks.order(created_at: :desc)
  end

  # From My decks (a page) or from a registration box's Import (JSON: the deck to pick).
  def create
    return refuse(t("decks.off")) unless Moxfield.enabled?

    link = params.expect(deck: [:link])[:link]
    return refuse_limit(waiting_full) if starts_import_while_full?(link)

    deck = Deck.add(current_user, link, priority: import_priority)
    deck ? added(deck) : refuse(t("decks.only_moxfield"))
  end

  def refresh
    return refuse(t("decks.off")) unless Moxfield.enabled?

    refusal = refresh_refusal
    return refuse_limit(refusal) if refusal

    @deck.refresh!

    respond_to do |format|
      format.html { redirect_to decks_path, bell_notice: t("decks.refreshing") }
      format.json { render json: { id: @deck.id, state: @deck.status } }
    end
  end

  # The registration box's preview frame (a local read, never Moxfield).
  def preview
    render html: helpers.turbo_frame_tag(turbo_frame_request_id || "deck_preview") {
      render_to_string(partial: "decks/preview", locals: { deck: @deck })
    }
  end

  # View cards (computers): the stored snapshot drawn into the deck_cards frame under the deck cards. A plain visit
  # (no frame) goes back to My decks; a deck still importing or failed has nothing to show.
  def cards
    return redirect_to(decks_path) unless turbo_frame_request?
    return head(:not_found) unless @deck.ready?

    render html: helpers.turbo_frame_tag("deck_cards") {
      render_to_string(partial: "decks/cards", locals: { deck: @deck })
    }
  end

  def destroy
    @deck.destroy!
    redirect_to decks_path, bell_notice: t("decks.removed")
  end

  private

  def added(deck)
    respond_to do |format|
      format.html { redirect_to decks_path, bell_notice: t("decks.added") }
      format.json { render json: { id: deck.id, label: helpers.deck_label(deck), state: deck.status } }
    end
  end

  def refuse(message)
    respond_to do |format|
      format.html { redirect_to decks_path, alert: message }
      format.json { render json: { error: message }, status: :unprocessable_content }
    end
  end

  def refuse_blocked
    blocked = Moxfield::Guard.blocked_until(current_user) or return
    refuse(Moxfield::Guard.blocked_message(blocked))
  end

  def refuse_limit(message) = refuse(Moxfield::Guard.refuse(current_user, message))

  def too_many
    blocked = Moxfield::Guard.strike!(current_user)
    return refuse(Moxfield::Guard.blocked_message(blocked)) if blocked

    request.format.json? ? head(:too_many_requests) : redirect_to(decks_path, alert: t("decks.too_many"))
  end

  # The registration box's Import (JSON) is for an event: it goes first in the queue.
  def import_priority = request.format.json? ? :event : :new_deck

  def starts_import_while_full?(link) = Deck.new_import?(current_user, link) && Deck.busy?(current_user)

  def refresh_refusal
    return t("decks.refresh_wait", seconds: @deck.refresh_wait) unless @deck.refreshable?

    waiting_full if Deck.busy?(current_user)
  end

  def waiting_full = t("decks.waiting_full", count: Deck::MAX_WAITING)

  def set_deck = (@deck = current_user.decks.find(params.expect(:id)))
end
