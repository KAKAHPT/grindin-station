# frozen_string_literal: true

module EventMessages
  # Sends a message from the staff to every player still in the event (not dropped, not on the waiting list) who has
  # an account: one notification each. With `to` (event participant ids) only those of them get it. Returns the
  # message and how many players got it.
  class Send
    Sent = Data.define(:message, :recipients)

    def self.call(event:, sender:, body:, to: nil)
      EventMessage.transaction do
        message = event.event_messages.create!(user: sender, body: body)
        players = reachable(event)
        players = players.where(id: to) if to.present?
        user_ids = players.pluck("players.user_id").uniq
        notify(user_ids, message)
        Audit.record("event_message_sent", actor: sender, event: event, recipients: user_ids.size)
        Sent.new(message: message, recipients: user_ids.size)
      end
    end

    # One insert for everybody (a big event has hundreds of players), not one per player.
    def self.notify(user_ids, message)
      return if user_ids.empty?

      about = { kind: "event_message", subject_type: "EventMessage", subject_id: message.id }
      rows = user_ids.map { |user_id| { user_id: user_id, **about } }
      created = Notification.insert_all(rows).pluck("id") # rubocop:disable Rails/SkipsModelValidations
      Notifications::BroadcastCountJob.perform_later(user_ids)
      Push.later("event_message", created)
    end

    # The players a message can reach: enrolled, with an account.
    def self.reachable(event)
      event.event_participants.enrolled.joins(:player).where.not(players: { user_id: nil })
    end
  end
end
