# frozen_string_literal: true

module Euro
  # /euro/news/:slug: one published piece of the championship's news. A draft answers 404 to everyone.
  class ArticlesController < ApplicationController
    allow_unauthenticated_access
    layout "public"

    def show
      @article = Article.published.find_by!(slug: params.expect(:slug))
      @championship = Championship.current
    end
  end
end
