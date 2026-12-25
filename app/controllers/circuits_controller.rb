# frozen_string_literal: true

class CircuitsController < ApplicationController
  include EventTickets

  skip_before_action :require_authentication

  # ?sort=: featured (featured first, then newest), name or organizer (by name, then circuit name).
  SORTS = %w[featured name organizer].freeze

  # The circuits, narrowed by the events' filter bar (search on the circuit name, organizer; season, country and
  # format through the circuit's visible events) and sorted. Draft and canceled events are left out of the lists
  # and the counts.
  def index
    @sort = params[:sort].to_s.presence_in(SORTS) || "featured"
    @filters = ticket_filters
    @filter_options = ticket_filter_options
    @circuits = filter_circuits(sorted_circuits, @filters).preload(event_organizer: :user).with_attached_banner
      .page(params[:page])
    @tournament_counts, @league_counts, @card_figures, @card_facts = circuit_card_counts(@circuits)
  end

  STANDINGS_SHOWN = 20

  # Standings show the top 20 unless ?all=1; events show the upcoming ones (end_time from now) unless ?filter=past.
  def show
    @circuit = Circuit.preload(:final_event, event_organizer: [{ logo_attachment: :blob },
                                                               { user: { avatar_attachment: :blob } }])
      .find(params[:id])
    @standings = @circuit.standings.preload(player: { user: { avatar_attachment: :blob } }).to_a
    @show_all = params[:all].present?
    @past = params[:filter] == "past"
    @view = events_view
    load_events
    load_posts
    load_final
  end

  # The side panel a standings name opens (a turbo frame of the circuit page): the player's place, their events
  # with the points each paid and which ones count. Its address alone goes to the circuit page.
  def player
    @circuit = Circuit.find(params[:id])
    return redirect_to circuit_path(@circuit, locale: params[:locale]) unless turbo_frame_request?

    @place, @standing = ranked_standing(params[:player_id])
    @results = Circuits::PlayerResults.call(@circuit, @standing.player)
    # Each row shows its event's banner: the covers in one query.
    covers = { cover_attachment: :blob }
    ActiveRecord::Associations::Preloader.new(records: @results.map(&:event), associations: covers).call
  end

  # The Metagame tab (owner, 2026-12-11): the site's Metagame page, from this circuit's finished tournaments, under the
  # Circuit tab's banner (its next dates too).
  def metagame # rubocop:disable Metrics/MethodLength -- one line per part of the page
    # One tournament after the other is read the same way (each kept afterwards): alike enough to read as an N+1.
    Prosopite.pause
    @circuit = Circuit.find(params[:id])
    @calendar = calendar_of(@circuit)
    @site = Metagame::Site.new({}, @circuit) # no filters: the circuit is its own period (owner, 2026-12-20)
    @commanders = @site.commanders
    @champions = @site.champions
    @cards = @site.cards
    @figures = @site.figures
    @arts = @site.arts
  ensure
    Prosopite.resume
  end

  private

  # A circuit ending in a final (2026-12-17): the final while it is listed (not a draft, canceled or unlisted) and its
  # winner.
  def load_final
    final = @circuit.final_event if @circuit.final?
    return if final.nil? || final.hidden_from_public? || final.unlisted

    @final = final
    @champion = @circuit.final_champion
  end

  # A player's place in the circuit and their standings row; not found when they are not ranked.
  def ranked_standing(player_id)
    standings = @circuit.standings.to_a
    index = standings.index { |standing| standing.player_id == player_id } || raise(ActiveRecord::RecordNotFound)
    [index + 1, standings[index]]
  end

  # The filter bar's choices come from the events of circuits only.
  def visible_events = super.listed.where.not(circuit_id: nil)

  # This filter is about the circuit's own organizer, not whoever organizes its events together.
  def ticket_organizer_ids(events) = events.distinct.pluck(:event_organizer_id)

  def filter_circuits(scope, filters)
    scope = scope.where("circuits.name ILIKE ?", "%#{Circuit.sanitize_sql_like(filters[:q])}%") if filters[:q]
    scope = scope.where(event_organizer_id: filters[:organizer].first) if filters[:organizer]
    through_events = filters.slice(:season, :country, :play, :players)
    return scope if through_events.empty?

    scope.where(id: filter_tickets(visible_events, through_events).select(:circuit_id))
  end

  def sorted_circuits
    case @sort
    when "name" then Circuit.order(name: :asc)
    when "organizer" then Circuit.joins(event_organizer: :user).order("users.name ASC", name: :asc)
    else Circuit.order(featured: :desc, created_at: :desc)
    end
  end

  # The circuit's feed: the latest posts about its events. None while the Social feed is off: its link and likes
  # would lead to the feed's 404 (owner on staging, 2026-12-09).
  def load_posts
    return @posts = [] unless Features.on?(:feed)

    @posts = circuit_posts.recent.preload(:event, user: [:event_organizer, { avatar_attachment: :blob }]).limit(3).to_a
    @posts_count = circuit_posts.count
    @liked_ids =
      if current_user
        PostLike.where(user: current_user,
                       post_id: @posts.map(&:id)).pluck(:post_id).to_set
      else
        Set.new
      end
  end

  def circuit_posts
    Post.in_circuit(@circuit).visible
  end

  def load_events
    @tournaments = circuit_events(@circuit.tournaments)
    @leagues = circuit_events(@circuit.leagues)
    @enrolled = enrolled_counts(@tournaments + @leagues)
    @partners = Circuits::Partners.new(@circuit, @tournaments + @leagues)
  end

  def calendar_of(circuit)
    Circuits::Calendar.new(circuit.tournaments.visible.listed.to_a + circuit.leagues.visible.listed.to_a)
  end

  def circuit_events(scope) = ticket_preload(scope.visible.listed.order(start_time: :desc)).to_a
end
