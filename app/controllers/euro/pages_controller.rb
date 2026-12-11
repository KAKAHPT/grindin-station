# frozen_string_literal: true

module Euro
  # /euro: the public page of the cEDH European Championship, one tab at a time (?tab=).
  class PagesController < ApplicationController
    allow_unauthenticated_access
    layout "public"

    TABS = %w[overview about organizers].freeze

    def show
      @tab = TABS.include?(params[:tab]) ? params[:tab] : TABS.first
      @championship = Championship.current
      @photos = @championship.photos_attachments.includes(:blob).to_a
      @circuit = Circuit.new
      @figures = Figures.new(@championship, @circuit)
    end
  end
end
