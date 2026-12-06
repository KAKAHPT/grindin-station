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
        user_ids = players.pluck("players.user_id")
        notifications = Notify.create_for(user_ids, kind: "event_message", subject: message)
        Audit.record("event_message_sent", actor: sender, event: event, recipients: notifications.size)
        Sent.new(message: message, recipients: notifications.size)
      end
    end

    # The players a message can reach: enrolled, with an account.
    def self.reachable(event)
      event.event_participants.enrolled.joins(:player).where.not(players: { user_id: nil })
    end
  end
end
