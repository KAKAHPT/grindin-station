# frozen_string_literal: true

# /road-to-euro (owner, 2026-12-16): the Road to the cEDH European Championship. ?tab=events|qualified, the events
# tab ?show=upcoming|played, ?country= on both, ?page= on Qualified.
class RoadController < ApplicationController
  allow_unauthenticated_access
  layout "public"

  TABS = %w[events qualified].freeze

  def show
    @tab = open_tab
    @show = events_shown
    @board = Road::Board.new(country: params[:country])
    @qualified = @board.qualified(page: params[:page]) if @tab == "qualified"
    @arts = CommanderArt.for(art_names) if @tab == "events"
  end

  private

  def open_tab = TABS.include?(params[:tab]) ? params[:tab] : TABS.first

  def events_shown = params[:show] == "played" ? "played" : "upcoming"

  # The champion commanders and, on Played, each winner's: "Kraum, Ludevic's Opus / Tymna the Weaver".
  def art_names
    rows = @board.champions.pluck(:names)
    rows += played_winners.map { |entry| Road::Board.names(entry) } if @show == "played"
    rows.compact_blank.map { |row| row.join(" / ") }.uniq
  end

  def played_winners = @board.played.filter_map { |event| @board.winner(event) }
end
