# frozen_string_literal: true

# /events: the public tournaments and leagues (upcoming by default, ?filter=past) as a grid of tickets or a list
# (?view=, remembered in a cookie), narrowed by the filter bar (search, season, country, organizer, format), under
# the featured strip and the viewer's own events running now.
class EventsController < ApplicationController
  include EventTickets

  skip_before_action :require_authentication

  VIEWS = %w[grid list].freeze
  FEATURED_LIMIT = 10
  NEXT_UP = 4
  KINDS = %w[tournaments leagues].freeze

  def index
    @past = params[:filter] == "past"
    @view = events_view
    # ?kind= narrows the page to tournaments or to leagues (only while leagues are on).
    @filters = ticket_filters.merge(kind: kind_filter).compact
    @filter_options = ticket_filter_options
    @featured = featured_tickets
    ongoing_tournaments = ongoing_tickets(Tournament)
    ongoing_leagues = Features.on?(:leagues) ? ongoing_tickets(League) : []
    @ongoing = ongoing_tournaments + ongoing_leagues
    @next_up = next_up_tickets
    # An event shown under "running now" or "Upcoming events" is not listed again below it.
    shown = @ongoing + @next_up
    @tournaments = ticket_scope(Tournament, past: @past, except: shown.grep(Tournament), filters: @filters)
    @leagues = ticket_scope(League, past: @past, except: shown.grep(League), filters: @filters)
    @leagues = @leagues.none unless Features.on?(:leagues) && @filters[:kind] != "tournaments"
    @tournaments = @tournaments.none if @filters[:kind] == "leagues"
    @enrolled = enrolled_counts(@tournaments.to_a + @leagues.to_a + @ongoing + @featured + @next_up)
  end

  private

  # A known ?view= wins and is remembered for a year; an unknown one is the grid for this request only; without it,
  # the cookie or the grid.
  def events_view
    if VIEWS.include?(params[:view])
      cookies[:events_view] = { value: params[:view], expires: 1.year, httponly: true, same_site: :lax }
      params[:view]
    elsif params.key?(:view)
      "grid"
    else
      VIEWS.include?(cookies[:events_view]) ? cookies[:events_view] : "grid"
    end
  end

  def kind_filter = (params.permit(:kind)[:kind].presence_in(KINDS) if Features.on?(:leagues))

  # The next events still to start, soonest first, shown above the lists of the rest ("Upcoming events"): only on
  # the first page of the upcoming view, by date and with no filter set, so a search, another order or a later page
  # lists what was asked for.
  def next_up_tickets
    return [] if @past || @filters.any? || ticket_sort != "date" || params[:page].to_i > 1

    ticket_preload(not_finished.where(start_time: Time.current..).where.not(id: @ongoing.map(&:id))
                               .order(:start_time)).limit(NEXT_UP).to_a
  end

  # Featured visible events running now or upcoming, soonest first.
  def featured_tickets
    ticket_preload(not_finished.where(featured: true).where(end_time: Time.current..).order(:start_time))
      .limit(FEATURED_LIMIT).to_a
  end

  # A finished event is past at once, even before its dates (both state enums map finished to the same integer).
  def not_finished = visible_events.where.not(state: Tournament.states.fetch("finished"))
end
