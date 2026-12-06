# frozen_string_literal: true

require "test_helper"

module EventMessages
  class SendTest < ActiveSupport::TestCase
    setup do
      @event = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
      @sender = users(:organizer_user)
    end

    test "every player in the event with an account gets the message as a notification" do
      sent = Send.call(event: @event, sender: @sender, body: "  Lunch break from 13:00\n to 14:00.  ")

      assert_equal "Lunch break from 13:00 to 14:00.", sent.message.body
      assert_equal 4, sent.recipients
      users = @event.event_participants.map { |participant| participant.player.user }
      users.each do |user|
        notification = user.notifications.find_by!(kind: "event_message")
        assert_equal sent.message, notification.subject
        assert_nil notification.read_at
      end
      assert_equal 4, AuditEvent.where(action: "event_message_sent", event: @event).last.data["recipients"]
    end

    test "dropped and waitlisted players and guests get nothing" do
      dropped, waiting, guest, = @event.event_participants.to_a
      dropped.update_columns(dropped: true) # rubocop:disable Rails/SkipsModelValidations
      waiting.update_columns(waitlisted: true) # rubocop:disable Rails/SkipsModelValidations
      guest.player.update_columns(user_id: nil) # rubocop:disable Rails/SkipsModelValidations

      assert_equal 1, Send.call(event: @event, sender: @sender, body: "Report your results").recipients
    end

    test "an empty or too long message is refused and notifies nobody" do
      assert_no_difference -> { Notification.count } do
        assert_raises(ActiveRecord::RecordInvalid) { Send.call(event: @event, sender: @sender, body: "   ") }
        assert_raises(ActiveRecord::RecordInvalid) { Send.call(event: @event, sender: @sender, body: "a" * 301) }
      end
    end

    test "the notifications go with the message when the event is deleted" do
      Send.call(event: @event, sender: @sender, body: "Hello")
      assert_difference -> { Notification.where(kind: "event_message").count }, -4 do
        @event.event_messages.destroy_all
      end
    end
    test "with chosen players only they get it; players of another event or dropped ones never do" do
      first, second, dropped, = @event.event_participants.to_a
      dropped.update_columns(dropped: true) # rubocop:disable Rails/SkipsModelValidations
      outsider = TournamentBuilder.build(players: 4,
                                         organizer: event_organizers(:standard_organizer)).event_participants.first

      sent = Send.call(event: @event, sender: @sender, body: "Table 3 is waiting for you",
                       to: [first.id, second.id, dropped.id, outsider.id])

      assert_equal 2, sent.recipients
      assert_equal [first, second].map { |participant| participant.player.user_id }.sort,
                   Notification.where(subject: sent.message).pluck(:user_id).sort
    end
  end
end
