# frozen_string_literal: true

# /events: the public tournaments and leagues (upcoming by default, ?filter=past) as a grid of tickets or a list
# (?view=, remembered in a cookie), narrowed by the filter bar (search, season, country, organizer, format), under
# the featured strip and the viewer's own events running now.
class EventsController < ApplicationController
  include EventTickets

  skip_before_action :require_authentication

  FEATURED_LIMIT = 10
  NEXT_UP = 4
  # Computers show each group as one sliding row of up to 12 tickets (owner, 2026-12-15); Upcoming events then lists
  # the next 12, the first four of them being NEXT_UP (phones show only those).
  ROW = 12
  # Upcoming events reach this far ahead (owner, 2026-12-22); a later event is in the Tournaments or Leagues lists.
  UPCOMING = 60.days
  KINDS = %w[tournaments leagues].freeze
  CIRCUITS_LIMIT = 9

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
    upcoming = next_up_tickets
    @next_up = upcoming.first(NEXT_UP)
    @next_up_more = upcoming.drop(NEXT_UP)
    # An event shown under "running now" or "Upcoming events" is not listed again in its own section (owner,
    # 2026-12-21, tournaments and leagues alike: with every ECL and Nationals event listed, repeats make no sense).
    shown = @ongoing + @next_up
    @tournaments = ticket_scope(Tournament, past: @past, except: shown.grep(Tournament), filters: @filters)
    @leagues = ticket_scope(League, past: @past, except: shown.grep(League), filters: @filters)
    @leagues = @leagues.none unless Features.on?(:leagues) && @filters[:kind] != "tournaments"
    @tournaments = @tournaments.none if @filters[:kind] == "leagues"
    @events_count = @tournaments.total_count + @leagues.total_count + @next_up.size
    @enrolled = enrolled_counts(@tournaments.to_a + @leagues.to_a + @ongoing + @featured + upcoming)
    load_circuits
  end

  # GET /events/upcoming: every listed event starting within UPCOMING, tournaments and leagues together, soonest
  # first (the Upcoming events row's See all on a computer; owner, 2026-12-15).
  def upcoming
    @view = events_view
    @events = ticket_preload(starting_soon.order(:start_time, :id))
      .page(params[:page]).per(24)
    @enrolled = enrolled_counts(@events.to_a)
  end

  private

  # Circuits, after Leagues (owner, 2026-12-08): the circuits of the events this page lists (so the filters and
  # Upcoming · Past apply), featured first, then the newest; none when the page is narrowed to one kind of event.
  def load_circuits
    @circuits = []
    return unless Features.on?(:circuits) && @filters[:kind].nil?

    lists = [@tournaments, @leagues].map { |scope| scope.except(:limit, :offset, :order).select(:circuit_id) }
    ids = (@ongoing + @next_up).filter_map(&:circuit_id)
    @circuits = Circuit.where(id: ids).or(Circuit.where(id: lists[0])).or(Circuit.where(id: lists[1]))
      .order(featured: :desc, created_at: :desc).limit(CIRCUITS_LIMIT)
      .preload(event_organizer: :user).with_attached_banner.to_a
    @circuit_counts = circuit_card_counts(@circuits)
  end

  def kind_filter = (params.permit(:kind)[:kind].presence_in(KINDS) if Features.on?(:leagues))

  # The next events still to start, soonest first, shown above the lists of the rest ("Upcoming events"): only on
  # the first page of the upcoming view, by date and with no filter set, so a search, another order or a later page
  # lists what was asked for.
  def next_up_tickets
    return [] if @past || @filters.any? || ticket_sort != "date" || params[:page].to_i > 1

    ticket_preload(starting_soon.where.not(id: @ongoing.map(&:id)).order(:start_time)).limit(ROW).to_a
  end

  def starting_soon = not_finished.where(start_time: Time.current..UPCOMING.from_now)

  # Featured visible events running now or upcoming, soonest first.
  def featured_tickets
    ticket_preload(not_finished.where(featured: true).where(end_time: Time.current..).order(:start_time))
      .limit(FEATURED_LIMIT).to_a
  end

  # A finished event is past at once, even before its dates (both state enums map finished to the same integer).
  def not_finished = listed_events.where.not(state: Tournament.states.fetch("finished"))
end
