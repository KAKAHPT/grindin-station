# frozen_string_literal: true

require "test_helper"

# An organizer's message to the players of their community, as the bell writes it.
class CommunityMessageNoticeTest < ActionView::TestCase
  include NotificationsHelper
  include Collaborators

  test "an organizer's message names them and opens their page, or the notices while there are no such pages" do
    organizer = event_organizers(:standard_organizer)
    message = CommunityMessage.create!(event_organizer: organizer, body: "See you <b>Sunday</b>")
    link =
      lambda do
        notification_line(Notification.create!(user: users(:player_one), kind: "community_message",
                                               subject: CommunityMessage.find(message.id)))
      end

    assert_includes link.call, "#{organizer.name}: See you &lt;b&gt;Sunday&lt;/b&gt;"
    assert_includes link.call, %(href="#{organizer_profile_path(organizer.user.handle)}")
    organizer.update!(suspended_at: Time.current)
    assert_includes link.call, %(href="#{notifications_path}")
    organizer.update!(suspended_at: nil)
    Features.switch!(:organizers, false)
    assert_includes link.call, %(href="#{notifications_path}")
  end

  test "a page of organizers' messages asks for the organizers once" do
    organizers = [event_organizers(:standard_organizer), other_organizer, other_organizer]
    organizers.each_with_index do |organizer, i|
      message = CommunityMessage.create!(event_organizer: organizer, body: "Message #{i}")
      Notification.create!(user: users(:player_one), kind: "community_message", subject: message)
    end
    rows = notifications_popover_locals(users(:player_one))[:notifications]

    assert_no_queries { assert_equal 3, rows.map { |row| notification_text(row) }.uniq.size }
  end
end
