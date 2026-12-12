# frozen_string_literal: true

module Organizer
  # Message the team from the Judge Center (2026-12-12): to the event's owner and staff organizers and judges, or only
  # to the chosen ones; each gets it on the bell. Answered like Message players: in place, as a turbo stream.
  class StaffMessagesController < EventMessagesController
    def create
      event = staffed_event
      sent = StaffMessages::Send.call(event: event, sender: current_user, body: params.dig(:message, :body).to_s,
                                      to: Array(params.dig(:message, :recipient_ids)).map(&:to_s).first(100))
      answer(event, :notice, t("flash.notice.staff_message_sent", count: sent.recipients))
    rescue ActiveRecord::RecordInvalid
      answer(event, :alert, t("flash.alert.event_message_invalid", max: EventMessage::MAX_LENGTH),
             :unprocessable_content)
    end
  end
end
