# frozen_string_literal: true

module Registrations
  # Signs a player up: refused once the swiss started, or when the event is by invitation and the player has none;
  # anyone already waiting takes a free place first; when the event is full the player joins the end of the waitlist
  # (when enabled) or is refused. The caller checks the terms were accepted. by_organizer: signed up by the staff, not
  # by the player (EventParticipant#reporting_email).
  class Enroll
    def self.call(event:, player:, decklist: nil, commander: nil, by_organizer: false) # rubocop:disable Metrics/MethodLength
      event.with_lock do
        guard!(event, player)
        event.fill_from_waitlist!

        attributes = { event: event, player: player, decklist: decklist, commander: commander, accepted_terms: true,
                       added_by_organizer: by_organizer }
        unless event.places_left.positive?
          raise Full unless event.waitlist_enabled

          attributes[:waitlisted] = true
          attributes[:waitlist_position] = event.event_participants.maximum(:waitlist_position).to_i + 1
        end
        EventParticipant.create!(attributes).tap { |participant| announce(participant) }
      end
    end

    # The registration is told in the notifications (bell): registered, or the waiting list with the place read live
    # from the entry.
    def self.announce(participant)
      kind = participant.waitlisted? ? "waitlisted" : "registered"
      Notify.create_for([participant.player.user_id], kind: kind, subject: participant)
    end
    private_class_method :announce

    def self.guard!(event, player)
      raise ArgumentError, "a player is required" if player.nil?

      guard_open!(event)
      raise AlreadyEnrolled if event.event_participants.exists?(player: player)
      raise JudgeOfEvent if judge_of?(event, player)
      raise NotInvited if event.invitation_only && !event.invited?(player.user)
    end
    private_class_method :guard!

    # Self-registration only while the organizer keeps it open (closing registrations must stick) and, with an
    # opening time, from that time on (owner, 2026-12-17).
    def self.guard_open!(event)
      raise NotYetOpen if event.registration_waiting?
      raise Closed unless event.accepts_registrations?
    end
    private_class_method :guard_open!

    # A judge never plays the event they judge (owner, 2026-12-09).
    def self.judge_of?(event, player) = EventStaff.judges.exists?(event: event, user_id: player.user_id)
    private_class_method :judge_of?
  end
end
