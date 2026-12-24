# frozen_string_literal: true

module StreamKit
  # Which events a person may stream, and opening one. The event's organizer must have the kit; the person owns the
  # event or is on its Staff as Organizer or Caster. Asked again on every request of the dock.
  class OpenEvent
    ROLES = %w[organizer caster].freeze
    STATES = %w[registration_open registration_closed swiss single_elimination finished].freeze
    # A finished tournament stays in the list for its last screens.
    AFTER = 2.days
    PRACTICE = "practice"

    Row = Data.define(:event, :kit, :role)

    def initialize(user)
      @user = user
    end

    # Being played first, then the next ones, then the ones just finished.
    def rows
      @rows ||=
        events.filter_map { |event| row(event) }
          .sort_by { |row| [order_of(row.event), (row.event.start_time - Time.current).abs] }
    end

    # The person's own kit, for the practice event and for who has no event yet.
    def own_kit
      @own_kit ||= Kit.active.includes(event_organizer: :user).joins(:event_organizer)
        .find_by(event_organizers: { user_id: @user.id, suspended_at: nil })
    end

    # The role in the event open on this kit; nil: not (or no longer) allowed.
    def role_in(kit) # rubocop:disable Metrics/CyclomaticComplexity
      return unless kit&.usable?
      return ("organizer" if kit.event_organizer.user_id == @user.id) if kit.practice?
      return if kit.event.nil? || kit.event.event_organizer_id != kit.event_organizer_id

      role = @user.staff_role_for(kit.event)
      role if ROLES.include?(role)
    end

    # Opens the event on its organizer's kit. Another event starts from an empty stage; the same one goes on as it was.
    # @raise [StreamKit::Command::Refused] "busy": the kit is streaming another event, which is not this person's
    # @return [StreamKit::Kit, nil]
    def open!(id)
      return open_practice! if id == PRACTICE

      row = rows.find { |candidate| candidate.event.id == id } or return
      switch(row.kit, event: row.event, practice: false)
    end

    private

    def open_practice! = own_kit && switch(own_kit, event: nil, practice: true)

    def switch(kit, event:, practice:)
      kit.with_lock do
        same = kit.event_id == event&.id && kit.practice? == practice
        unless same
          raise Command::Refused, "busy" if busy?(kit)

          kit.update!(event: event, practice: practice, history: [], version: kit.version + 1,
                      state: fresh(kit))
        end
      end
      kit.announce
      kit
    end

    # An organizer has one kit: a Caster of next month's event must not take today's off the air.
    def busy?(kit)
      return false if kit.event.nil? || (kit.event.over? && !kit.just_over?)

      kit.obs_on? && kit.event_organizer.user_id != @user.id && role_in(kit).nil?
    end

    # seq and rev go on growing, so a dock or OBS still looking at the other event follows.
    def fresh(kit)
      old = Stage.of(kit)
      Stage::DEFAULTS.merge("seq" => old["seq"] + 1, "rev" => old["rev"] + 1, "casters" => old["casters"])
    end

    def events
      Tournament.staffed_by(@user).not_suspended.where(format: "multiplayer", state: STATES)
        .where("events.state <> ? OR events.end_time > ?", Tournament.states[:finished], AFTER.ago)
        .where("events.end_time > ? OR events.state IN (?)", AFTER.ago, playing)
        .includes(event_organizer: [:user, { logo_attachment: :blob }]).to_a
    end

    def playing = Tournament.states.values_at(*Event::BEING_PLAYED & Tournament.states.keys)

    def opens?(kit, event) = kit.active? || (kit.event_id == event.id && kit.usable?)

    def row(event)
      kit = kits[event.event_organizer_id]
      role = event.event_organizer.user_id == @user.id ? "organizer" : staff_roles[event.id]
      return unless kit && ROLES.include?(role) && opens?(kit, event)

      Row.new(event: event, kit: kit, role: role)
    end

    def kits
      @kits ||= Kit.where(revoked_at: nil,
                          event_organizer_id: events_owner_ids).includes(:event).index_by(&:event_organizer_id)
    end

    def events_owner_ids = Tournament.staffed_by(@user).distinct.pluck(:event_organizer_id)

    def staff_roles = @staff_roles ||= EventStaff.where(user_id: @user.id).pluck(:event_id, :role).to_h

    def order_of(event)
      return 0 if event.ongoing?

      event.finished? ? 2 : 1
    end
  end
end
