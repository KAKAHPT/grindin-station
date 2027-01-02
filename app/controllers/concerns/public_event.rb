# frozen_string_literal: true

# Finds the event of a public /t/:slug page. A draft or canceled event exists only for its staff.
module PublicEvent
  extend ActiveSupport::Concern

  HIDDEN_STATES = Event::HIDDEN_STATES

  # Raised when a page is asked for at an event's older address (EventLink): the visitor is sent to the same page at
  # the event's own address.
  class Moved < StandardError
    attr_reader :location

    def initialize(location)
      @location = location
      super("moved")
    end
  end

  included do
    rescue_from(Moved) { |moved| redirect_to moved.location, status: :moved_permanently }
    # Not over a page: the player stays where the button was.
    rescue_from(NoInternet::Held) { redirect_back_or_to(root_path, alert: t("no_internet.held.player")) }
  end

  private

  # The viewer's role in the event, for the button into Organizer mode; a site admin without one may look.
  def load_staff_role(event)
    @staff_role = current_user&.staff_role_for(event)
    @admin_may_look = @staff_role.nil? && current_user&.admin?
  end

  # The cover is preloaded for the event header card (attachment + blob only, no variant/preview lookups). An older
  # address of the tournament (its organizer changed the link) leads a page to the same page at the new one; an
  # action sent to it (a report, a check-in) is done at once.
  def find_public_event!
    link = params.expect(:slug)
    event = ensure_public!(Tournament.preload(cover_attachment: :blob).at_link(link) || raise(ActiveRecord::RecordNotFound))
    moved!(event_moved_path(link, event)) unless event.own_link?(link)
    event
  end

  # The league at its link (EventLink), at an older link (sent on to the same page at the new one) or at its code, the
  # address the site gave before 2026-12-21 (served there, the page naming its link as its own address).
  def find_public_league!(scope, link)
    link = link.to_s
    return ensure_public!(scope.find(link)) if link.match?(EventLink::CODE)

    league = ensure_public!(scope.at_link(link) || raise(ActiveRecord::RecordNotFound))
    moved!(event_moved_path(link, league)) unless league.own_link?(link)
    league
  end

  # The same page at the event's own address: /t/old/standings?q=ana gives /t/new/standings?q=ana (a league's under
  # /leagues).
  def event_moved_path(link, event)
    base = event.is_a?(League) ? "/leagues" : "/t"
    path = request.path.sub(%r{\A#{base}/#{Regexp.escape(link)}(?=[/.]|\z)}, "#{base}/#{event.slug}")
    request.query_string.present? ? "#{path}?#{request.query_string}" : path
  end

  # Only a page is sent on; a form sent to the older address is served there.
  def moved!(location)
    raise Moved, location if request.get? || request.head?
  end

  # Works for any Event (tournament or league); returns the event.
  def ensure_public!(event)
    hidden = event.hidden_from_public? && !current_user&.staff_role_for(event)
    raise ActiveRecord::RecordNotFound if hidden
    # A computer is running it without internet: its pages open, nothing on them changes it.
    raise NoInternet::Held if event.no_internet_held? && !(request.get? || request.head?)

    Time.zone = event.local_zone # every hour on an event's pages is its own place's
    event
  end
end
