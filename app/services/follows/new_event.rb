# frozen_string_literal: true

module Follows
  # Tells the people who follow an organizer about a new event, under the bell (2026-12-22): once per person
  # and event, never the people who organize it, work on it or are in it. Called from Follows::NewEventJob only.
  module NewEvent
    OPENED = "followed_event"
    TOGETHER = "followed_event_together"
    KINDS = [OPENED, TOGETHER].freeze

    extend self

    # The event's first time open to everyone. The stamp and the notices are written together, under its lock.
    def announce(event)
      event.with_lock do
        next if event.followers_told_at || !open?(event)

        event.update_columns(followers_told_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
        tell(event.event_organizer, event, kind: OPENED, subject: event)
        event.event_collaborations.accepted.includes(event_organizer: :user).order(:responded_at).each do |collab|
          tell(collab.event_organizer, event, kind: TOGETHER, subject: collab)
        end
      end
    end

    # An organization accepted to organize an event that is already announced: its own followers hear of it.
    def joined(collaboration)
      event = collaboration.event
      event.with_lock do
        next unless event.followers_told_at && open?(event) && collaboration.reload.accepted?

        tell(collaboration.event_organizer, event, kind: TOGETHER, subject: collaboration)
      end
    end

    # Whoever organizes it, works on it, is or was registered, or was told already.
    def knowing(event)
      together = event.event_collaborations.live.joins(:event_organizer).pluck("event_organizers.user_id")
      players = event.event_participants.joins(:player).pluck("players.user_id")
      [event.event_organizer&.user_id, *together, *event.event_staff.pluck(:user_id), *players, *told(event)]
        .compact.uniq
    end

    private

    def open?(event) = event.open_to_everyone? && !event.hidden_from_public?

    # Nothing while following is off: nobody could unfollow.
    def tell(organizer, event, kind:, subject:)
      person = organizer&.user
      return if person.nil? || person.anonymized? || organizer.suspended? ||
                organizer.hidden_by_admin? || !Follow.on?

      ids = person.followers.where(blocked_at: nil, anonymized_at: nil).where.not(id: knowing(event)).ids
      Notify.create_for(ids, kind: kind, subject: subject)
    end

    def told(event)
      Notification.where(kind: [*KINDS, Circuits::NewEvent::KIND], subject_type: %w[Event EventCollaboration],
                         subject_id: [event.id, *event.event_collaborations.ids]).pluck(:user_id)
    end
  end
end
