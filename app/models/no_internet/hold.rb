# frozen_string_literal: true

module NoInternet
  # A computer is running the event: from here until it is released the site refuses every other change to it. Set by
  # the computer itself or from a phone (no laptop), one at a time per event, and never released by time: a silent
  # computer is exactly what emergency mode looks like. The number goes up with each new hold, so a computer whose
  # event was taken back finds out.
  class Hold < ApplicationRecord
    # Another computer has the event.
    class Taken < StandardError; end
    # The organizer took the event back from this computer.
    class TakenBack < StandardError; end
    # The tournament came back to the site from another computer, or the site's version was chosen: it goes on there.
    class GoneOn < StandardError; end
    class NotAllowed < StandardError; end

    # updated: the site has everything; taken_back: by a person; kept_site: the site's version was chosen;
    # event_over: a site admin closed or canceled the event; left: nothing was done on the computer.
    REASONS = %w[updated taken_back kept_site event_over left].freeze
    BACK_ON_THE_SITE = %w[updated kept_site].freeze

    belongs_to :event
    belongs_to :user, optional: true
    belongs_to :released_by, class_name: "User", optional: true

    scope :standing, -> { where(released_at: nil) }

    validates :release_reason, inclusion: { in: REASONS }, allow_nil: true

    # The event's hold, made now, or kept alive when the same computer (or a phone) asks again. number: of the hold
    # this computer had, when it asks by itself: refused if somebody took the event back meanwhile. since: when its copy
    # was made: refused if the tournament has come back to the site after that without this computer.
    def self.take(event, by:, laptop: nil, number: nil, since: nil)
      hold =
        event.with_lock do
          refuse_gone_on(event, number, since) if laptop
          find_standing(event, by, laptop, number) || create_for(event, by, laptop, number)
        end
      hold.tell(:emergency_hold_taken) if hold.previously_new_record?
      hold
    end

    # Ends the event's hold, if there is one. The caller holds the event's lock.
    def self.release(event, reason:, by: nil)
      hold = standing.find_by(event: event)
      hold&.update!(released_at: Time.current, released_by: by, release_reason: reason)
      event.update_columns(no_internet_held: false) # rubocop:disable Rails/SkipsModelValidations -- no change to the event itself
      hold
    end

    # While an update is written the site refuses every other change, also when nobody has the event: its list came from
    # a file, or the event was taken back. nil when somebody has it already. The caller holds the event's lock.
    def self.take_to_write(event, by:, laptop:)
      return if !NoInternet.on? || !NoInternet.fits?(event) || standing.exists?(event: event)

      create_for(event, by, laptop, nil)
    end

    # The event's hold when another computer than this one has it. One set from a phone is nobody's yet.
    def self.of_another(event, laptop)
      standing.where(event: event).where.not(laptop: [nil, laptop]).first
    end

    # "Take the event back", from any device.
    def self.take_back(event, by:)
      hold = event.with_lock { release(event, reason: "taken_back", by: by) }
      hold&.tell(:emergency_hold_taken_back)
      hold
    end

    # The computer that has the event gives it back, having done nothing with it. Anything else is not its to end: the
    # laptop's id and the number are known to all the staff, so it is also the person who took it, or was there last.
    def self.leave(event, laptop:, number:, by:)
      mine = { event: event, laptop: laptop, number: number, user: by }
      hold = event.with_lock { release(event, reason: "left", by: by) if standing.exists?(mine) }
      hold&.tell(:emergency_hold_taken_back)
      hold
    end

    def self.find_standing(event, by, laptop, number)
      hold = standing.find_by(event: event)
      return hold if hold.nil? || laptop.nil?
      raise Taken if hold.laptop && hold.laptop != laptop

      # A hold set from a phone passes to the computer when it shows up, but not to one that had lost the event.
      refuse_taken_back(event, number) if hold.laptop.nil?
      hold.update!(last_seen_at: Time.current, laptop: laptop, user: by)
      hold
    end

    def self.create_for(event, by, laptop, number)
      raise NotAllowed unless NoInternet.on? && NoInternet.fits?(event)

      refuse_taken_back(event, number)
      event.update_columns(no_internet_held: true) # rubocop:disable Rails/SkipsModelValidations -- no change to the event itself
      now = Time.current
      create!(event: event, user: by, laptop: laptop, taken_at: now, last_seen_at: now,
              number: where(event: event).maximum(:number).to_i + 1)
    end

    def self.refuse_taken_back(event, number)
      raise TakenBack if number && find_by(event: event, number: number)&.release_reason == "taken_back"
    end

    # A computer switched on again late must not lock a tournament that is being played on the site. Its own update
    # brought it back: it asks again only when it did more after that.
    def self.refuse_gone_on(event, number, since)
      last = where(event: event).where.not(released_at: nil).order(:number).last
      return unless last&.release_reason.in?(BACK_ON_THE_SITE)
      return if [last.number, last.release_reason] == [number, "updated"]

      raise GoneOn if number ? last.number >= number : since && last.released_at > since
    end
    private_class_method :find_standing, :create_for, :refuse_taken_back, :refuse_gone_on

    # The audit line, and one refresh of the pages open on the event: they say who is running it.
    def tell(action)
      Audit.record(action, subject: self, event: event, number: number)
      NoInternet.refresh_pages(event_id)
    end
  end
end
