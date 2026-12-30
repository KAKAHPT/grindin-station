# frozen_string_literal: true

# The public event lists (/events, /tournaments, /leagues, /circuits/:id) render shared/_event_ticket: covers and
# organizers preloaded, enrolled counts and latest published round numbers in one query each.
module EventTickets # rubocop:disable Metrics/ModuleLength -- one filter more
  extend ActiveSupport::Concern
  include NearMeFilter

  FILTER_KEYS = %i[q season country organizer play players near].freeze
  # ?players=: only events with at least this many players enrolled (2026-12-06).
  SIZES = [20, 50, 100].freeze
  # ?sort=: date (upcoming soonest first, past latest first), organizer (by name, then date), name, or near (nearest
  # first, then date; only while Near me is on).
  SORTS = %w[date organizer name near].freeze
  # ?view=: tickets in a grid or one row per event (/events and the organizer page share the choice).
  VIEWS = %w[grid list].freeze

  private

  # A known ?view= wins and is remembered for a year; an unknown one is the grid for this request only; without it,
  # the cookie or the grid.
  def events_view
    view = params[:view]
    return remember_events_view(view) if VIEWS.include?(view)
    return "grid" if params.key?(:view)

    cookies[:events_view].presence_in(VIEWS) || "grid"
  end

  def remember_events_view(view)
    cookies[:events_view] = { value: view, expires: 1.year, httponly: true, same_site: :lax }
    view
  end

  # Visible (not draft or canceled) events of a type, upcoming soonest first or past latest first, one page.
  # "Upcoming" is everything not over yet: still to start, or past its start and before its end (a league with
  # registration open for weeks, a tournament whose first round is late). An event running now (a live swiss or
  # cut, whatever its dates say) stays there too until it finishes, as on the landing; a finished one is past at
  # once, even before its end date.
  # except: events already shown elsewhere on the page (the viewer's running now); filters: from ticket_filters.
  def ticket_scope(klass, past:, except: [], filters: {})
    scope = filter_tickets(klass.visible.listed.where.not(id: except.map(&:id)), filters)
    scope = past ? scope.over : scope.not_over
    ticket_preload(sort_tickets(scope, past: past)).page(params[:page]).load
  end

  def ticket_sort = known_sort(SORTS)

  def sort_tickets(scope, past:)
    by_date = past ? { start_time: :desc } : { start_time: :asc }
    case ticket_sort
    when "organizer" then scope.joins(event_organizer: :user).order("users.name ASC").order(by_date)
    when "name" then scope.order(name: :asc).order(by_date)
    when "near" then near_me.order(scope).order(by_date)
    else scope.order(by_date)
    end
  end

  # The /events filters from the URL (spec M13 D13), unknown values dropped: q, season (Integer), country,
  # organizer ([id, name, handle] of a listed organizer), play (one of Event::PLAYS, M15 D5; `format` is Rails'
  # request format), players (one of SIZES) and near (NearMe).
  def ticket_filters # rubocop:disable Metrics/AbcSize,Metrics/MethodLength -- one entry per filter
    @ticket_filters ||=
      begin
        given = params.permit(*FILTER_KEYS)
        options = ticket_filter_options
        {
          q: given[:q].to_s.strip.presence,
          season: given[:season].to_i.presence_in(options[:seasons]),
          country: given[:country].to_s.upcase.presence_in(options[:countries]),
          organizer: options[:organizers].find { |_, _, handle| handle == given[:organizer] },
          play: given[:play].presence_in(Event.plays_on),
          players: given[:players].to_i.presence_in(SIZES),
          near: near_me
        }.compact
      end
  end

  # The filter bar's choices over the visible tournaments and leagues, one query each: start years newest first,
  # countries and [id, name, handle] of the organizers by name.
  def ticket_filter_options
    @ticket_filter_options ||=
      begin
        visible = listed_events
        {
          seasons: visible.distinct.pluck(Arel.sql(Event::SEASON_SQL)).sort.reverse,
          countries: visible.where.not(country: nil).distinct.order(:country).pluck(:country),
          organizers: ticket_filter_organizers(visible)
        }
      end
  end

  # Tournaments and leagues in one query: the state enum lives on the subclasses, and both map the hidden states
  # (draft, canceled) to the same integers, so the base class can filter them by value.
  # While leagues are paused (config/features.yml) only tournaments are listed. A suspended organizer's unfinished
  # events are left out: their pages answer 404 (Event#hidden_from_public?).
  def visible_events
    (Features.on?(:leagues) ? Event : Tournament).not_suspended
      .where.not(state: Tournament.states.values_at(*Event::HIDDEN_STATES))
  end

  # What the public lists show: the visible events that are not unlisted (2026-12-17). The viewer's own
  # events (My events: playing, saved) keep visible_events.
  def listed_events = visible_events.listed

  def ticket_filter_organizers(events)
    EventOrganizer.joins(:user).where(id: ticket_organizer_ids(events))
      .where(users: { anonymized_at: nil }).where.not(users: { handle: nil })
      .order("users.name").pluck(:id, "users.name", "users.handle")
  end

  def ticket_organizer_ids(events) = EventOrganizer.ids_of(events)

  def organized_tickets(scope, organizer) = scope.where(id: Event.organized_by(organizer.first).select(:id))

  def filter_tickets(scope, filters) # rubocop:disable Metrics/AbcSize -- one line per filter
    scope = scope.where(filters.slice(:country))
    scope = filters[:near].within(scope) if filters[:near]
    scope = scope.with_play(filters[:play]) if filters[:play]
    scope = organized_tickets(scope, filters[:organizer]) if filters[:organizer]
    scope = scope.where("#{Event::SEASON_SQL} = ?", filters[:season]) if filters[:season]
    search_tickets(sized_tickets(scope, filters[:players]), filters[:q])
  end

  # Only the events with at least this many players (as their tickets count them); every event without a minimum.
  def sized_tickets(scope, minimum)
    return scope unless minimum

    scope.where(id: EventParticipant.counted.group(:event_id).having("COUNT(*) >= ?", minimum).select(:event_id))
  end

  # The event name or address (spec M13 ruling R2: not the organizer, which has its own filter); every event
  # without a text.
  def search_tickets(scope, text)
    return scope unless text

    scope.where("events.name ILIKE :q OR events.address ILIKE :q", q: "%#{Event.sanitize_sql_like(text)}%")
  end

  # The signed-in viewer's own events of a type running now (none for a visitor).
  def ongoing_tickets(klass) = ticket_preload(klass.not_suspended.for_player(current_user&.player).ongoing).to_a

  # What a circuit card (circuits/_card) counts: tournaments and leagues per circuit, then its players and season,
  # then its state, leader, next event and Road tickets (Circuits::CardFacts).
  def circuit_card_counts(circuits)
    ids = circuits.map(&:id)
    listed = visible_events.listed
    [Tournament.visible.listed.where(circuit_id: ids).group(:circuit_id).count,
     League.visible.listed.where(circuit_id: ids).group(:circuit_id).count,
     Circuit.card_figures(listed.where(circuit_id: ids)), Circuits::CardFacts.for(circuits, listed)]
  end

  def ticket_preload(scope)
    scope.preload(cover_attachment: :blob, event_organizer: { user: { avatar_attachment: :blob } })
  end

  def enrolled_counts(events)
    Event.load_latest_published_round_numbers(events)
    EventParticipant.counts(events.map(&:id))
  end
end
