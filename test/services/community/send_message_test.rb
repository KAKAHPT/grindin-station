# frozen_string_literal: true

require "test_helper"

module Community
  # An organizer writes to people who played their tournaments, under the bell.
  class SendMessageTest < ActiveSupport::TestCase
    include ActionMailer::TestHelper
    include CommunityWorld
    include Collaborators

    setup do
      @organizer = other_organizer
      @me = @organizer.user
      @rita, @marek = %w[Rita Marek].map { |name| community_player(name) }
      played([@rita, @marek])
    end

    def write(body, *players, by: @me, organizer: @organizer)
      SendMessage.call(organizer: organizer, by: by, body: body, player_ids: players.map { |p| p.try(:id) || p })
    end

    def refusal
      yield
      flunk "not refused"
    rescue Refused => e
      e.reason
    end

    def rung = Notification.where(kind: "community_message").map { |row| row.user.name }.sort

    test "each gets one notice under the bell, no e-mail, audited with the count and never the text" do
      sent = nil
      assert_no_enqueued_emails { sent = write("  5 € off\n the Porto Masters  ", @rita, @marek) }

      assert_equal [2, "5 € off the Porto Masters", 2],
                   [sent.recipients, sent.message.body, sent.message.recipients_count]
      assert_equal %w[Marek Rita], rung
      assert_equal [sent.message], Notification.where(kind: "community_message").map(&:subject).uniq
      audit = AuditEvent.for_action("community_message_sent").sole
      assert_equal [@me, @organizer, { "recipients" => 2 }], [audit.actor_user, audit.subject, audit.data]
    end

    test "it is no phone notice" do
      assert_not Push::KINDS.key?("community_message")
    end

    test "only this organizer's players, whatever is sent" do
      stranger = community_player("Stranger")
      played([stranger], organizer: event_organizers(:standard_organizer))

      assert_equal 1, write("Hello", @rita, stranger, SecureRandom.uuid, "x").recipients
      assert_equal %w[Rita], rung
      assert_equal(:nobody, refusal { write("Hello", stranger) })
    end

    test "who does not take messages, is blocked or removed gets nothing, and the window says so" do
      silent, blocked, gone = %w[Silent Blocked Gone].map { |name| community_player(name) }
      played([silent, blocked, gone])
      silent.user.update!(organizer_messages: false)
      blocked.user.update!(blocked_at: Time.current)
      Accounts::Anonymize.call(user: gone.user)
      everybody = [@rita, silent, blocked, gone]

      list = SendMessage.preview(organizer: @organizer, by: @me, player_ids: everybody.map(&:id))
      assert_equal([%w[Rita], %w[Blocked Silent], []],
                   [list.to_tell, list.not_taking, list.over_limit].map { |users| users.map(&:name).sort })
      sent = write("Hello", *everybody)
      assert_equal [1, 2, 0], [sent.recipients, sent.not_taking, sent.over_limit]
      assert_equal %w[Rita], rung
    end

    test "two messages a player in 24 hours from one organizer; those over it are left out and counted" do
      write("One", @rita)
      write("Two", @rita)
      sent = write("Three", @rita, @marek)

      assert_equal [1, 1], [sent.recipients, sent.over_limit]
      assert_equal(:nobody, refusal { write("Four", @rita) })
      assert_equal 3, CommunityMessage.count
      another = other_organizer
      played([@rita], organizer: another)
      assert_equal 1, write("From somebody else", @rita, organizer: another, by: another.user).recipients
      travel 25.hours
      assert_equal 1, write("Four", @rita).recipients
    end

    test "the same words again in the same day reach only who does not have them" do
      write("Sunday at 10", @rita)

      assert_equal(:told, refusal { write("Sunday  at 10", @rita) })
      assert_equal 1, write("Sunday at 10", @rita, @marek).recipients
      assert_equal %w[Marek Rita], rung
    end

    test "twenty sends an organizer in 24 hours, five hundred players at once" do
      20.times { |i| @organizer.community_messages.create!(user: @me, body: "Message #{i}") }

      assert_equal(:day_limit, refusal { write("One more", @rita) })
      travel 25.hours
      assert_equal 1, write("One more", @rita).recipients
      assert_equal(:too_many, refusal { write("Hello", *Array.new(501) { SecureRandom.uuid }) })
    end

    test "an empty or too long text is refused and tells nobody" do
      assert_equal(%i[text text], [" \n ", "a" * 301].map { |body| refusal { write(body, @rita) } })
      assert_equal 1, write("a" * 300, @rita).recipients
    end

    test "only the organizer's own person, while the account is active" do
      assert_equal(:not_yours, refusal { write("Hello", @rita, by: users(:organizer_user)) })
      @organizer.update!(suspended_at: Time.current)
      assert_equal(:not_yours, refusal { write("Hello", @rita) })
      assert_empty rung
    end

    test "the notices go with the message" do
      write("Hello", @rita)
      assert_difference(-> { Notification.where(kind: "community_message").count }, -1) do
        @organizer.community_messages.destroy_all
      end
    end
  end
end
