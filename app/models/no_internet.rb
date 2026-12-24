# frozen_string_literal: true

# Emergency mode (module `no_internet`, 2026-12-24): a tournament goes on without internet on the organizer's
# computer, which afterwards sends the site the list of what was done. Its tables are `no_internet_*`.
module NoInternet
  # An event a computer is running (events.no_internet_held) takes no other change: raised where one is asked for.
  class Held < StandardError; end

  # Who may run an event without internet: the roles that may undo a round and drop a player today.
  ROLES = %w[organizer judge].freeze
  STATES = %w[swiss single_elimination].freeze

  def self.table_name_prefix = "no_internet_"

  def self.on? = Features.on?(:no_internet)

  # A multiplayer tournament being played. Leagues and 1v1 have no emergency mode.
  def self.fits?(event) = event.is_a?(Tournament) && event.multiplayer? && event.state.in?(STATES)

  # For a step that waited for the event's row, which is read again under its lock: a computer may have taken the event
  # meanwhile. The update itself (SiteWrite) is what the event is held for. Raises Held.
  def self.refuse_held!(event)
    raise Held if event.no_internet_held? && !Quiet.on?
  end

  # The emergency page's own scripts, in a map of their own (layouts/no_internet).
  def self.importmap = @importmap ||= Importmap::Map.new.draw(Rails.root.join("config/importmap_no_internet.rb"))

  # Whether the emergency page itself exists: also with the module off while a computer still holds an event, because
  # another one may have to open its file.
  # The way to stop it everywhere: Admin → Modules. The computers that kept the page ask for its worker again when they
  # open it with internet; the worker then deletes the page, the rules and the copies there and removes itself, unless
  # a tournament is still being run on that computer (pages/worker.js.erb). A page that is there but does not start is
  # replaced by the site's at the next opening.
  def self.page? = on? || Tournament.exists?(no_internet_held: true)

  # Whether the event's addresses exist. With the module off only an event a computer still holds, or one whose
  # update is being followed, so that nobody loses a tournament already played.
  def self.reachable?(event_id)
    on? || Tournament.exists?(id: event_id, no_internet_held: true) || Update.exists?(event_id: event_id)
  end

  # Everybody's open pages once, on the round the site is at now: a computer took the event or gave it back. The staff's
  # Judge Center too: its buttons are refused meanwhile.
  def self.refresh_pages(event_id)
    round = Round.where(event_id: event_id).order(:number).last or return

    Live::BroadcastRoundJob.perform_later(round, tables: true)
    LiveBroadcasts.refresh_judge_center(event_id)
  end
end
