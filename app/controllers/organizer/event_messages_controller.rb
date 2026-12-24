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
      answer(event, :notice, t("flash.notice.event_message_sent", count: sent.recipients))
    rescue ActiveRecord::RecordInvalid
      answer(event, :alert, t("flash.alert.event_message_invalid", max: EventMessage::MAX_LENGTH),
             :unprocessable_content)
    end

    private

    # The dialog asks for a turbo stream: the notice (or the alert) and the sender's own bell change in place, the
    # page is not loaded again (owner, 2026-12-06: sending seemed to freeze the page). Without it, back to the page.
    def answer(event, kind, text, status = :ok)
      respond_to do |format|
        format.turbo_stream { render status: status, turbo_stream: streams(kind, text) }
        format.html { redirect_back_or_to [:organizer, event], kind => text }
      end
    end

    def streams(kind, text)
      unread = current_user.unread_notifications_count
      [turbo_stream.remove_all("#notices [data-flash=#{kind}]"),
       turbo_stream.append("notices", partial: "shared/notices", locals: { messages: { kind => text } }),
       turbo_stream.replace("notifications_unread_count", partial: "notifications/unread_count",
                                                          locals: { unread: unread })]
    end
  end
end
