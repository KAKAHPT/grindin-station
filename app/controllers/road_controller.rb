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
  end

  private

  def open_tab = TABS.include?(params[:tab]) ? params[:tab] : TABS.first

  def events_shown = params[:show] == "played" ? "played" : "upcoming"
end
