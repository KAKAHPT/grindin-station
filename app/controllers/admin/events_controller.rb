# frozen_string_literal: true

module Admin
  # /admin/events: every tournament and league, newest first, filtered by GET params (search, state, play = one of
  # Event::PLAYS, tier, organizer handle, metagame = out); Featured, the tier (M13 D16) and whether a cEDH tournament
  # counts in the site's metagame are editable here.
  class EventsController < BaseController
    PER_PAGE = 50

    FILTERS = %i[q state play tier organizer featured metagame].freeze
    # Tournament and league states; the shared ones have the same integer in both.
    STATES = (Tournament.states.keys | League.states.keys).freeze

    def index
      # permit keeps only plain strings: ?q[]=x is dropped, not a 500.
      @filters = params.slice(*FILTERS).permit(*FILTERS)
      @events =
        filtered(Event.includes(event_organizer: :user)).order(created_at: :desc).page(params[:page]).per(PER_PAGE)
      Event.load_players_counts(@events)
      @featured_waiting = Event.featured_waiting.count
    end

    # Featured is the admins' call: `to=on` approves an organizer's request (or features an event unasked), `to=off`
    # declines it or takes the event off; without `to` it flips. The organizer is told either way.
    def featured
      event = Event.find(params.expect(:id))
      on = params[:to].present? ? params[:to] == "on" : !event.featured
      Events::FeaturedRequest.decide(event, featured: on)
      redirect_to back_to_index, notice: t("admin.events.featured_saved")
    end

    # The rankings rebuild (debounced) writes the invitational points from the new tier.
    def tier
      event = Event.find(params.expect(:id))
      tier = params.expect(:tier).presence_in(Event::TIERS)
      return redirect_to back_to_index, alert: t("admin.events.tier_invalid") unless tier

      change_tier(event, tier) if tier != event.tier
      redirect_to back_to_index, notice: t("admin.events.tier_saved")
    end

    # `to=out` leaves a tournament out of the site's Metagame page and the circuits' Metagame tabs, anything else takes
    # it back (owner, 2026-12-16: tournaments that have nothing to do with it must not move the metagame). The
    # tournament's own Metagame tab stays as it is.
    def metagame
      event = Event.find(params.expect(:id))
      out = params[:to] == "out"
      change_metagame(event, out) if out != event.metagame_excluded
      redirect_to back_to_index, notice: t(out ? "admin.events.metagame_out_saved" : "admin.events.metagame_in_saved")
    end

    # `to=off` keeps an event off the public site, anything else puts it back (Events::OnSite).
    def on_site
      event = Event.find(params.expect(:id))
      on = params[:to] != "off"
      Events::OnSite.switch(event, on: on)
      redirect_to back_to_index, notice: t(on ? "admin.on_site.on_saved" : "admin.on_site.off_saved", name: event.name)
    end

    private

    def change_metagame(event, out)
      event.update_columns(metagame_excluded: out, updated_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
      Audit.record(out ? "metagame_excluded" : "metagame_included", subject: event, event: event)
    end

    def change_tier(event, tier)
      from = event.tier
      event.update_columns(tier: tier, updated_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
      Audit.record("tier_changed", subject: event, event: event, from: from, to: tier)
      Rankings::RebuildJob.schedule!
    end

    # The list with the filters and page the row was on (the forms send them as filters[...] and page, since the
    # tier filter and the new tier share a name).
    def back_to_index
      filters = params.fetch(:filters, {})
      filters = filters.respond_to?(:permit) ? filters.permit(*FILTERS) : {}
      admin_events_path(**filters.to_h.symbolize_keys.compact_blank, page: params[:page].presence)
    end

    def filtered(scope) # rubocop:disable Metrics/AbcSize -- one line per filter
      filters = @filters.to_h.symbolize_keys.compact_blank
      scope = play_scope(scope.where(filters.slice(:tier)), filters[:play])
      scope = state_scope(scope, filters[:state]) if filters[:state]
      scope = organizer_scope(scope, filters[:organizer]) if filters[:organizer]
      scope = featured_scope(scope, filters[:featured])
      scope = scope.where(metagame_excluded: true) if filters[:metagame] == "out"
      filters[:q] ? search(scope, filters[:q].strip) : scope
    end

    # Featured: waiting for an admin's word, or featured now; anything else is ignored.
    def featured_scope(scope, value)
      case value
      when "requested" then scope.featured_waiting
      when "on" then scope.where(featured: true)
      else scope
      end
    end

    # An unknown play is ignored.
    def play_scope(scope, play) = play.in?(Event::PLAYS) ? scope.with_play(play) : scope

    def organizer_scope(scope, handle) = scope.where(event_organizer: organizers.where(users: { handle: handle }))

    # swiss/single_elimination are tournaments only, play/finals leagues only; an unknown state matches nothing.
    def state_scope(scope, state)
      klasses = [Tournament, League].select { |klass| klass.states.key?(state) }
      return scope.none if klasses.empty?

      scope.where(type: klasses.map(&:name), state: klasses.first.states.fetch(state))
    end

    # The event name or slug, or the organizer's name or e-mail.
    def search(scope, text)
      q = "%#{Event.sanitize_sql_like(text)}%"
      named = organizers.where("users.name ILIKE :q OR users.email_address ILIKE :q", q: q)
      by_organizer = scope.where(event_organizer: named)
      scope.where("events.name ILIKE :q OR events.slug ILIKE :q", q: q).or(by_organizer)
    end

    def organizers = EventOrganizer.joins(:user)
  end
end
