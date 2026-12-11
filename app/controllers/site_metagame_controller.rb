# frozen_string_literal: true

# /metagame (owner, 2026-12-11; module `metagame`): the site's metagame, added up from every finished, visible cEDH
# tournament: most played commanders (podium, boxes, the whole table), latest champions, colours and most played
# cards. Filters ?period= (a year, 3m, all), ?country=, ?size=.
# Spec docs/superpowers/specs/2026-12-11-site-metagame-design.md
class SiteMetagameController < ApplicationController
  allow_unauthenticated_access

  def show
    # One tournament after the other is read the same way (each kept afterwards): alike enough to read as an N+1.
    Prosopite.pause
    @site = Metagame::Site.new(params.permit(:period, :country, :size))
    @commanders = @site.commanders
    @champions = @site.champions
    @cards = @site.cards
    @figures = @site.figures
    @arts = @site.arts
  ensure
    Prosopite.resume
  end
end
