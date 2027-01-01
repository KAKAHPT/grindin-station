# frozen_string_literal: true

# /metagame (module `metagame`): the site's metagame, added up from every finished, visible cEDH tournament. Three tabs
# (?tab=commanders|winners|cards), a search (?q=) and the filters ?period= (a year, 3m, all), ?country=, ?size=.
class SiteMetagameController < ApplicationController
  include MetagameList

  allow_unauthenticated_access

  def show
    # One tournament after the other is read the same way (each kept afterwards): alike enough to read as an N+1.
    Prosopite.pause
    @site = Metagame::Site.new(params.permit(:period, :country, :size))
    @figures = @site.figures
    load_metagame_list(@site)
  ensure
    Prosopite.resume
  end
end
