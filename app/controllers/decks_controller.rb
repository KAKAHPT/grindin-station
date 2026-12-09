# frozen_string_literal: true

# My decks (/decks, 2026-12-09): the player's Moxfield decks, brought over in the background by Moxfield::ImportJob.
# Free for every signed-in player. Adds and refreshes are limited per player so nobody can fill the site-wide queue.
class DecksController < ApplicationController
  IMPORTS_PER_MINUTE = 10

  rate_limit to: IMPORTS_PER_MINUTE, within: 1.minute, only: %i[create refresh], by: -> { current_user.id },
             with: -> { redirect_to decks_path, alert: t("decks.too_many") }

  before_action :set_deck, only: %i[refresh destroy]

  def index
    @decks = current_user.decks.order(created_at: :desc)
  end

  def create
    return redirect_to(decks_path, alert: t("decks.off")) unless Moxfield.enabled?

    deck = Deck.add(current_user, params.expect(deck: [:link])[:link])
    return redirect_to(decks_path, alert: t("decks.only_moxfield")) unless deck

    redirect_to decks_path, bell_notice: t("decks.added")
  end

  def refresh
    return redirect_to(decks_path, alert: t("decks.off")) unless Moxfield.enabled?
    return redirect_to(decks_path, alert: t("decks.refresh_wait", seconds: @deck.refresh_wait)) unless @deck.refresh!

    redirect_to decks_path, bell_notice: t("decks.refreshing")
  end

  def destroy
    @deck.destroy!
    redirect_to decks_path, bell_notice: t("decks.removed")
  end

  private

  def set_deck = (@deck = current_user.decks.find(params[:id]))
end
