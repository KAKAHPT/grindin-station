# frozen_string_literal: true

# Creates in-app notifications; each method returns the rows it created.
module Notify
  STAFF_ROLES = %w[organizer judge].freeze

  extend self

  # The event's owner plus its staff organizers and judges, once each; except: user ids to leave out.
  def staff(event, kind:, subject:, except: [])
    user_ids = event.event_staff.where(role: STAFF_ROLES).pluck(:user_id)
    user_ids << event.event_organizer.user_id
    create_for(user_ids - except, kind: kind, subject: subject)
  end

  # The event's owner plus its staff organizers (never judges or scorekeepers), once each.
  def organizers(event, kind:, subject:)
    user_ids = event.event_staff.where(role: "organizer").pluck(:user_id) << event.event_organizer&.user_id
    create_for(user_ids, kind: kind, subject: subject)
  end

  # Every user seated in the pod.
  def participants(pod, kind:, subject:)
    create_for(pod.users.pluck(:id), kind: kind, subject: subject)
  end

  # Every user playing the round: seated at a table or sitting it out with a bye (guests have no account).
  def round(round, kind:)
    participant_ids = round.seatings.pluck(:event_participant_id) + round.byes.pluck(:event_participant_id)
    user_ids = EventParticipant.where(id: participant_ids).joins(:player).pluck("players.user_id")
    create_for(user_ids, kind: kind, subject: round)
  end

  # One insert and one bell job for everybody: a big event has hundreds of players.
  def create_for(user_ids, kind:, subject:)
    ids = User.where(id: user_ids.compact.uniq).ids
    return [] if ids.empty?

    subject_type = subject.class.polymorphic_name
    rows = ids.map { |id| { user_id: id, kind: kind, subject_type: subject_type, subject_id: subject.id } }
    created = Notification.insert_all!(rows).pluck("id") # rubocop:disable Rails/SkipsModelValidations
    ActiveRecord.after_all_transactions_commit { Notifications::BroadcastCountJob.perform_later(ids) }
    Push.later(kind, created)
    Notification.where(id: created).to_a
  end
end
