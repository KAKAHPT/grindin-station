# frozen_string_literal: true

module Organizer
  # A message to all the players of a tournament or league, or only to the ones chosen in the dialog, sent by its
  # organizers and judges from the roster, the league's Players tab or the Judge Center; each gets it on the bell.
  class EventMessagesController < OrganizerController
    allow_roles :organizer, :judge

    rate_limit to: 20, within: 10.minutes, only: :create, by: -> { current_user.id },
               with: -> { redirect_back_or_to organizer_root_path, alert: t("flash.alert.event_message_limit") }

    def create
      event = staffed_event
      sent = EventMessages::Send.call(event: event, sender: current_user, body: params.dig(:message, :body).to_s,
                                      to: Array(params.dig(:message, :recipient_ids)).map(&:to_s).first(500))
      redirect_back_or_to [:organizer, event], notice: t("flash.notice.event_message_sent", count: sent.recipients)
    rescue ActiveRecord::RecordInvalid
      redirect_back_or_to [:organizer, event], alert: t("flash.alert.event_message_invalid", max: EventMessage::MAX_LENGTH)
    end
  end
end
