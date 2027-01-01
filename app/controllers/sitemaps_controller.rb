# frozen_string_literal: true

# /sitemap.xml for search engines: the public pages of the modules that are on, every visible tournament and league,
# the circuits, the organizers' pages, the public player profiles that have played a finished event and the teams with
# one of them. Drafts, canceled events, a suspended organizer's unfinished events, hidden profiles and removed accounts
# are left out.
# Staging never serves it (Staging::Gate blocks crawlers before this).
class SitemapsController < ApplicationController
  allow_unauthenticated_access

  # Module pages listed only while their module is on (config/features.yml, Admin → Modules).
  MODULE_PAGES = { leagues: :leagues_url, circuits: :circuits_url, rankings: :rankings_url,
                   organizers: :organizers_url, fairness: :fairness_url, euro: :euro_url,
                   metagame: :metagame_url, road: :road_url, api: :developers_url }.freeze

  def show
    @pages = fixed_pages + module_pages
    @events = visible_events
    @circuits = Features.on?(:circuits) ? Circuit.shown.select(:id, :updated_at).to_a : []
    @organizers = Features.on?(:organizers) ? organizer_handles : []
    @profiles = public_profiles
    @teams = Features.on?(:teams) ? public_teams : []
    expires_in 1.hour, public: true
  end

  private

  helper_method :euro_articles

  def fixed_pages = [root_url, events_url, tournaments_url, about_url, privacy_url]

  def module_pages = MODULE_PAGES.filter_map { |name, url| send(url) if Features.on?(name) }

  # One query. Event.visible needs the subclass (the state names cast through Tournament's or League's enum), so each
  # subclass gives its ids.
  def visible_events
    scope = Event.where(id: Tournament.visible.listed.select(:id))
    scope = scope.or(Event.where(id: League.visible.listed.select(:id))) if Features.on?(:leagues)
    scope.order(updated_at: :desc).select(:id, :type, :slug, :updated_at).to_a
  end

  def euro_articles = Features.on?(:euro) ? Euro::Article.latest.select(:slug, :updated_at).to_a : []

  def organizer_handles
    EventOrganizer.joins(:user).where(suspended_at: nil, hidden_by_admin: false, users: { anonymized_at: nil })
      .where.not(users: { handle: nil }).pluck("users.handle")
  end

  # Only profiles with something to show (2026-12-21): public, results shown and at least one finished event
  # played. An empty profile is a thin page with a person's name; its page asks search engines not to list it.
  def public_profiles = showing_results(Event.shown).where.not(handle: nil).select(:handle, :updated_at).to_a

  # Likewise a team, whose page shows tournaments only.
  def public_teams
    players = showing_results(Event.shown.where(type: "Tournament"))
    Team.where(id: TeamMembership.accepted.where(user_id: players.select(:id)).select(:team_id))
      .select(:slug, :updated_at).to_a
  end

  # Public accounts that show their results and played one of these events to its end.
  def showing_results(events)
    finished = EventParticipant.joins(:event).where(waitlisted: false, events: { state: Tournament.states[:finished] })
      .merge(events)
    played = Player.where(id: finished.select(:player_id)).select(:user_id)
    User.where(visibility: "public", anonymized_at: nil, show_results: true, id: played)
  end
end
