# frozen_string_literal: true

require "test_helper"

module Community
  # Two clicks, or two devices, in the same instant. Real threads on real connections, so no wrapping transaction; the
  # test removes what it made.
  class AtOnceTest < ActiveSupport::TestCase
    include ActionMailer::TestHelper
    include CommunityWorld
    include Collaborators

    self.use_transactional_tests = false

    setup do
      @started = Time.current
      @users = User.pluck(:id)
      @organizer = other_organizer
      @players = Array.new(4) { |i| community_player("Player #{i}") }
      played(@players)
    end

    teardown do
      Tournament.where(event_organizer: @organizer).find_each(&:destroy!)
      [Notification, AuditEvent].each { |model| model.where(created_at: @started..).delete_all }
      @organizer.destroy!
      Player.where(user_id: User.where.not(id: @users).select(:id)).find_each(&:destroy!)
      User.where.not(id: @users).find_each(&:destroy!)
    end

    test "the same invitations twice: one each, one e-mail each" do
      event = open_event
      counts = nil
      assert_enqueued_emails(4) { counts = at_once(2) { invite(event) } }

      assert_equal [0, 4], counts.sort
      assert_equal 4, event.event_invitations.count
    end

    test "two events at once never go past the day's limit" do
      events = [open_event("One"), open_event("Two")]
      Audit.record("community_invited", actor: @organizer.user, subject: @organizer, count: 495)
      results = at_once(2) { |i| invite(events[i]) }

      assert_equal [4, :day_limit].to_set, results.to_set
      assert_equal 4, EventInvitation.where(event: events).count
    end

    test "a player registers while they are being invited: never both refused, never stuck" do
      event = open_event
      results =
        at_once(2) do |i|
          next invite(event) if i.zero?

          Registrations::Enroll.call(event: Tournament.find(event.id), player: Player.find(@players.first.id))
          :registered
        end

      assert_includes results, :registered
      assert_equal 1, event.event_participants.count
      assert_operator event.event_invitations.count, :>=, 3
    end

    test "the same message twice: one each" do
      results =
        at_once(3) do
          SendMessage.call(organizer: EventOrganizer.find(@organizer.id), by: User.find(@organizer.user_id),
                           body: "Sunday at 10", player_ids: @players.map(&:id)).recipients
        end

      assert_equal %w[4 told told], results.map(&:to_s).sort
      assert_equal 4, Notification.where(kind: "community_message").count
      assert_equal 1, CommunityMessage.count
    end

    private

    def invite(event)
      Invite.call(organizer: EventOrganizer.find(@organizer.id), by: User.find(@organizer.user_id),
                  event: Tournament.find(event.id), player_ids: @players.map(&:id))
    end

    # What each of them answers, or the reason it was refused.
    def at_once(count)
      gate = Concurrent::CountDownLatch.new(1)
      threads = Array.new(count) { |i| Thread.new { once_open(gate) { yield i } } }
      gate.count_down
      threads.map(&:value)
    end

    def once_open(gate)
      ActiveRecord::Base.connection_pool.with_connection do
        gate.wait
        yield
      rescue Refused => e
        e.reason
      end
    end
  end
end
