# frozen_string_literal: true

# The box an organizer pastes on their own site (Organizer mode → API; owner, 2026-12-26): their next events, or the
# standings of a tournament, a league or a circuit. Inside anybody's page, so it knows nobody: no key, script, session
# nor cookie, and it finds things as the public API does, never as the pages do (they show a draft to its staff).
class EmbedsController < ApplicationController
  NEXT = 12
  ROWS = 200

  skip_before_action :require_authentication
  skip_forgery_protection
  skip_around_action :switch_locale
  before_action { request.format = :html } # .json or Accept: application/json: the box all the same
  around_action :in_its_language
  before_action :open_to_other_sites
  content_security_policy { |policy| policy.frame_ancestors "*" }
  layout "embed"

  rescue_from ActiveRecord::RecordNotFound do
    response.cache_control.clear
    in_its_language { render :gone, status: :not_found }
  end

  def organizer
    @organizer = EventOrganizer.find(params.expect(:id))
    raise ActiveRecord::RecordNotFound unless @organizer.reachable?

    @events = Event.public_of(@organizer).not_over.order(:start_time).limit(NEXT).to_a
    Event.load_players_counts(@events)
  end

  def tournament
    @event = found(Tournament)
    @rows = @event.standings_hidden? ? [] : Feeds::Standings.ranked(@event).first(ROWS)
    render :event
  end

  def league
    @event = found(League)
    @rows = @event.standings_hidden? ? [] : @event.standings_order.first(ROWS)
    render :event
  end

  def circuit
    @circuit = Circuit.shown.find(params.expect(:id))
    raise ActiveRecord::RecordNotFound unless @circuit.event_organizer.reachable?

    @rows = @circuit.standings.preload(player: :user).limit(ROWS).to_a
  end

  private

  # The site opens in the box's language too.
  def default_url_options = { locale: (I18n.locale unless I18n.locale == I18n.default_locale) }

  # An older link of the event still answers; a redirect would lead out of the box.
  def found(kind)
    event = kind.at_link(params.expect(:slug)) or raise ActiveRecord::RecordNotFound
    event.hidden_from_public? ? raise(ActiveRecord::RecordNotFound) : event
  end

  def in_its_language(&block)
    I18n.with_locale(available_locale(params[:lang]) || I18n.default_locale, &block)
  end

  def open_to_other_sites
    request.session_options[:skip] = true
    response.headers.delete("X-Frame-Options")
    expires_in 1.minute, public: true
  end
end
