# frozen_string_literal: true

require "test_helper"

module StaffMessages
  class SendTest < ActiveSupport::TestCase
    setup do
      @event = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
      @owner = @event.event_organizer.user
      @staff =
        %w[judge organizer scorekeeper].to_h do |role|
          user = User.create!(name: role.capitalize, email_address: "#{role}-#{SecureRandom.hex(3)}@example.com",
                              password: "password123")
          EventStaff.create!(event: @event, user: user, role: role)
          [role, user]
        end
    end

    test "the owner and the staff organizers and judges get it, never the sender nor a scorekeeper" do
      sent = Send.call(event: @event, sender: @staff["judge"], body: "I need help at table 3.")

      assert sent.message.to_staff
      assert_equal [@owner, @staff["organizer"]].map(&:id).sort,
                   Notification.where(kind: "staff_message").pluck(:user_id).sort
      assert_equal 2, sent.recipients
      assert_equal 0, Notification.where(kind: "event_message").count
      assert AuditEvent.exists?(action: "staff_message_sent", event: @event)
    end

    test "chosen people only, and nobody outside the staff even when asked" do
      outsider = users(:organizer_user)
      if outsider == @owner
        outsider = User.create!(name: "Out", email_address: "out-#{SecureRandom.hex(3)}@example.com",
                                password: "password123")
      end
      player = @event.event_participants.first.player.user

      sent = Send.call(event: @event, sender: @owner, body: "Deck check at table 2.",
                       to: [@staff["judge"].id, outsider.id, player.id, @staff["scorekeeper"].id])

      assert_equal [@staff["judge"].id], Notification.where(subject: sent.message).pluck(:user_id)
    end

    test "chosen people that are all outside the staff reach nobody" do
      sent = Send.call(event: @event, sender: @owner, body: "Hello", to: [SecureRandom.uuid])

      assert_equal 0, sent.recipients
    end

    test "an empty message is refused" do
      assert_raises(ActiveRecord::RecordInvalid) { Send.call(event: @event, sender: @owner, body: "  ") }
    end
  end
end
