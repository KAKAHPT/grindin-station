# frozen_string_literal: true

module Euro
  # /euro: the public page of the cEDH European Championship, one tab at a time (?tab=).
  class PagesController < ApplicationController
    allow_unauthenticated_access
    layout "public"

    TABS = %w[overview about qualified metagame organizers news].freeze

    def show
      @tab = TABS.include?(params[:tab]) ? params[:tab] : TABS.first
      @championship = Championship.current
      @photos = @championship.photos_attachments.includes(:blob).to_a
      numbers
    end

    private

    def numbers
      @circuit = Circuit.new
      @qualified = Qualified.new(country: params[:country], query: params[:q])
      @figures = Figures.new(@championship, @circuit, @qualified)
      @news = Article.latest.with_attached_cover
    end
  end
end
