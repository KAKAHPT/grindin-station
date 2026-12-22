# frozen_string_literal: true

module StaffMessages
  # A message from one of the event's staff to the others (Judge Center, 2026-12-12): the event's owner and its
  # staff organizers and judges, the people who can open the Judge Center, never the sender. With `to` (user ids)
  # only those of them get it; anyone else in `to` is ignored. One bell notice each (`staff_message`).
  class Send
    Sent = Data.define(:message, :recipients)

    def self.call(event:, sender:, body:, to: nil)
      EventMessage.transaction do
        message = event.event_messages.create!(user: sender, body: body, to_staff: true)
        user_ids = reachable_ids(event) - [sender.id]
        user_ids &= Array(to).map(&:to_s) if to.present?
        notify(user_ids, message)
        Audit.record("staff_message_sent", actor: sender, event: event, recipients: user_ids.size)
        Sent.new(message: message, recipients: user_ids.size)
      end
    end

    # Who can open the Judge Center: the event's owner, then its staff organizers and judges, once each.
    def self.reachable_ids(event)
      staff = event.event_staff.where(role: Notify::STAFF_ROLES).order(:created_at).pluck(:user_id)
      [event.event_organizer.user_id, *staff].compact.uniq
    end

    def self.notify(user_ids, message)
      return if user_ids.empty?

      about = { kind: "staff_message", subject_type: "EventMessage", subject_id: message.id }
      rows = user_ids.map { |user_id| { user_id: user_id, **about } }
      created = Notification.insert_all(rows).pluck("id") # rubocop:disable Rails/SkipsModelValidations
      Notifications::BroadcastCountJob.perform_later(user_ids)
      Push.later("staff_message", created)
    end
  end
end
