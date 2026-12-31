# frozen_string_literal: true

# An organizer's public page (/o/:handle): who they are and every public event they run, current or upcoming
# first, then the past ones. The handle is the organizer user's; a user without an organizer, or an anonymised
# one, answers 404.
class OrganizersController < ApplicationController
  include EventTickets

  allow_unauthenticated_access

  before_action :set_organizer, only: :show

  # The name the list shows, sorts and searches: the organizer's own (EventOrganizer#name), else the person's.
  SHOWN_NAME = "COALESCE(NULLIF(event_organizers.name, ''), users.name)"

  ON_THE_LIST = { listed: true, hidden_by_admin: false, suspended_at: nil, users: { anonymized_at: nil } }.freeze

  # /organizers: every organizer with a public handle who did not hide from the list (Organizer mode → About), those
  # with most events first, with their public event count and next event, those they organize with another organizer
  # included, as on their page (2026-12-22); filtered by name (q), country and Near me, in one of Organizers::Order's
  # orders.
  def index
    read_filters
    organizers = listed_organizers
    @countries = organizer_countries
    events = organizer_events(organizers.map(&:id))
    @events_counts = events.map(&:first).tally
    near_me ? show_nearest(events) : show_next(events)
    @organizers = in_order(organizers)
  end

  def show
    @view = events_view
    @upcoming = current_or_upcoming
    @past = past_page
    @events_count = visible_events.count
    @enrolled = enrolled_counts(@upcoming + @past.to_a)
    @road_figures = Road::Board.organizer_figures(@organizer) if Features.on?(:road)
    load_circuits
  end

  private

  # The organizer's circuits with their public event counts, featured first.
  def load_circuits
    @circuits = Circuit.where(event_organizer: @organizer).with_attached_banner.preload(event_organizer: :user)
      .order(featured: :desc, name: :asc).to_a
    events = public_events.where(circuit_id: @circuits.map(&:id))
    @tournament_counts, @league_counts, @card_figures = circuit_counts(events)
    @card_facts = Circuits::CardFacts.for(@circuits, public_events)
  end

  # Tournaments and leagues per circuit (one query), then the cards' figures.
  def circuit_counts(events)
    counts = events.group(:type, :circuit_id).count
    of = ->(type) { counts.filter_map { |(kind, circuit_id), count| [circuit_id, count] if kind == type }.to_h }
    [of.call("Tournament"), of.call("League"), Circuit.card_figures(events)]
  end

  def listed_organizers
    scope = EventOrganizer.joins(:user)
      .includes({ logo_attachment: :blob, banner_attachment: :blob },
                user: { avatar_attachment: :blob, banner_attachment: :blob })
      .where(**ON_THE_LIST).where.not(users: { handle: nil })
      .order(Arel.sql("LOWER(#{SHOWN_NAME})"))
    scope = scope.where("#{SHOWN_NAME} ILIKE ?", "%#{ActiveRecord::Base.sanitize_sql_like(@q)}%") if @q.present?
    scope = scope.where(users: { country: @country }) if @country
    scope.to_a
  end

  def read_filters
    @q = params[:q].to_s.strip
    @country = params[:country].to_s.strip.upcase.presence
    @sort = known_sort(Organizers::Order::SORTS)
  end

  # With Near me on, only who has an event near.
  def in_order(organizers)
    organizers = organizers.select { |organizer| @near_km.key?(organizer.id) } if near_me
    Organizers::Order.new(@sort, counts: @events_counts, next_events: @next_events, nearest: @near_km,
                                 country_name: helpers.method(:country_name)).call(organizers)
  end

  def organizer_countries
    EventOrganizer.joins(:user).where(**ON_THE_LIST)
      .where.not(users: { country: nil })
      .distinct.pluck("users.country").sort
  end

  # [organizer id, event id] of every public event each organizer created or organizes with its owner.
  def organizer_events(ids)
    public_events.where(event_organizer_id: ids).pluck(:event_organizer_id, :id) +
      EventCollaboration.accepted.where(event_organizer_id: ids, event_id: public_events.select(:id))
        .pluck(:event_organizer_id, :event_id)
  end

  # The next public event of each listed organizer, by id: the first still to start, else the one being played.
  def show_next(events)
    @near_km = {}
    @next_events = theirs(events, public_events.not_over).transform_values { |coming| next_of(coming) }
  end

  # With Near me on, the nearest of their events not over yet, within the distance, and how far it is (the soonest of
  # those at the same place).
  def show_nearest(events)
    near = theirs(events, near_me.order(near_me.within(public_events.not_over)).order(:start_time))
    @next_events = near.transform_values(&:first).compact
    @near_km = @next_events.transform_values { |event| near_me.km(event) }
  end

  # { organizer id => their events among these, in the given order }
  def theirs(events, among)
    among = among.where(id: events.map(&:last)).index_by(&:id)
    events.group_by(&:first).transform_values do |pairs|
      ids = pairs.map(&:last)
      among.values_at(*(among.keys & ids))
    end
  end

  def next_of(events)
    events = events.sort_by(&:start_time)
    events.find { |event| event.start_time.future? } || events.first
  end

  def set_organizer
    @user = User.find_by(handle: params.expect(:handle))
    @organizer = @user&.event_organizer
    raise ActiveRecord::RecordNotFound unless @organizer && !@user.anonymized?
  end

  def current_or_upcoming = ticket_preload(visible_events.not_over.order(:start_time)).to_a

  def past_page
    ticket_preload(visible_events.over.order(start_time: :desc)).page(params[:page]).load
  end

  # Tournaments and leagues in one query: the state enum lives on the subclasses, and both map the hidden states
  # (draft, canceled) to the same integers, so the base class can filter them by value.
  # Its own events and those it accepted to organize with their owner (EventCollaboration, 2026-12-21).
  def visible_events = public_events.organized_by(@organizer.id)

  # An organizer an admin keeps off the site finds their events on their own page, opened by its link.
  def public_events
    (@organizer&.hidden_by_admin? ? Event.where(unlisted: false) : Event.listed).not_suspended
      .where.not(state: Tournament.states.values_at(*Event::HIDDEN_STATES))
  end
end
