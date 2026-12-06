# frozen_string_literal: true

module EventMessages
  # Sends a message from the staff to every player still in the event (not dropped, not on the waiting list) who has
  # an account: one notification each. Returns the message and how many players got it.
  class Send
    Sent = Data.define(:message, :recipients)

    def self.call(event:, sender:, body:)
      EventMessage.transaction do
        message = event.event_messages.create!(user: sender, body: body)
        user_ids = event.event_participants.enrolled.joins(:player).pluck("players.user_id")
        notifications = Notify.create_for(user_ids, kind: "event_message", subject: message)
        Audit.record("event_message_sent", actor: sender, event: event, recipients: notifications.size)
        Sent.new(message: message, recipients: notifications.size)
      end
    end
  end
end
