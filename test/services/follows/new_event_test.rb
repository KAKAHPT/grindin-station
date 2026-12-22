# frozen_string_literal: true

require "test_helper"

module Follows
  # Following an organizer (owner, 2026-12-22): a notice under the bell when one of their events opens to everyone,
  # once per person and event.
  class NewEventTest < ActiveSupport::TestCase # rubocop:disable Metrics/ClassLength -- one test per rule
    include ActiveJob::TestHelper
    include Collaborators

    setup do
      @organizer = event_organizers(:standard_organizer)
      @fan = person("Fan")
      Follow.create!(follower: @fan, followed: @organizer.user)
    end

    def person(name)
      User.create!(name: name, email_address: "#{name.downcase}-#{SecureRandom.hex(3)}@example.com",
                   password: "password123")
    end

    def open_event(**values)
      perform_enqueued_jobs do
        Tournament.create!({ name: "Cup", event_organizer: @organizer, start_time: 5.days.from_now,
                             end_time: 6.days.from_now }.merge(values))
      end
    end

    def told(user = @fan) = Notification.where(user: user, kind: NewEvent::KINDS)

    test "a new tournament and a new league tell each follower once" do
      event = open_event
      assert_equal [["followed_event", event.id]], told.pluck(:kind, :subject_id)
      assert event.reload.followers_told_at
      perform_enqueued_jobs { event.update!(name: "Another name") }
      assert_equal 1, told.count

      perform_enqueued_jobs do
        League.create!(name: "League", event_organizer: @organizer, wager_percentage: 10, start_time: 1.day.from_now,
                       end_time: 1.month.from_now)
      end
      assert_equal 2, told.count
    end

    test "a draft, an unlisted event and one by invitation wait until they open to everyone" do
      draft = open_event(state: :draft)
      unlisted = open_event(unlisted: true)
      invited = open_event(invitation_only: true)
      assert_empty told
      perform_enqueued_jobs do
        draft.update!(state: :registration_open)
        unlisted.update!(unlisted: false)
        invited.update!(invitation_only: false)
      end
      assert_equal [draft, unlisted, invited].map(&:id).sort, told.pluck(:subject_id).sort
    end

    test "an event already over says nothing" do
      open_event(start_time: 3.days.ago, end_time: 2.days.ago)
      assert_empty told
    end

    test "canceled before the notice goes says nothing, and closing and reopening later says nothing more" do
      event = Tournament.create!(name: "Cup", event_organizer: @organizer, start_time: 5.days.from_now,
                                 end_time: 6.days.from_now)
      event.update_columns(state: Tournament.states[:canceled]) # rubocop:disable Rails/SkipsModelValidations
      NewEvent.announce(Event.find(event.id))
      assert_empty told
      assert_nil event.reload.followers_told_at

      shown = open_event
      late = person("Late")
      Follow.create!(follower: late, followed: @organizer.user)
      admin = users(:organizer_user)
      perform_enqueued_jobs do
        %w[close reopen cancel restore].each { |step| Events::Control.take(shown.reload, step, by: admin) }
        shown.reload.update!(name: "Renamed")
      end
      assert_equal 1, told.count
      assert_empty told(late)
    end

    test "whoever organizes it, works on it or is in it is not told; a guest in it leaves the others told" do
      event = open_event(state: :draft)
      staff = person("Staff")
      player = person("Player")
      [staff, player].each { |user| Follow.create!(follower: user, followed: @organizer.user) }
      event.event_staff.create!(user: staff, role: "judge")
      event.event_participants.create!(player: player.player || Player.create!(user: player), accepted_terms: true)
      guest = Player.create!(key: "guest-x", guest_name: "Guest")
      event.event_participants.create!(player: guest, accepted_terms: true)
      perform_enqueued_jobs { event.update!(state: :registration_open) }

      assert_equal 1, told.count
      assert_empty told(staff)
      assert_empty told(player)
    end

    test "blocked followers are skipped, a suspended organizer tells nobody" do
      @fan.update_columns(blocked_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
      open_event
      assert_empty told
      @fan.update_columns(blocked_at: nil) # rubocop:disable Rails/SkipsModelValidations
      @organizer.update!(suspended_at: Time.current)
      open_event
      assert_empty told
    end

    test "a partner's followers hear when it accepts, and nobody hears twice" do
      partner = other_organizer
      other = person("Other")
      Follow.create!(follower: other, followed: partner.user)
      Follow.create!(follower: @fan, followed: partner.user)
      event = open_event
      collab = Collaborations::Invite.call(event: event, organizer: partner, give_access: false, by: @organizer.user)
      perform_enqueued_jobs { Collaborations::Answer.call(collaboration: collab, accept: true, by: partner.user) }

      assert_equal [["followed_event_together", collab.id]], told(other).pluck(:kind, :subject_id)
      assert_equal %w[followed_event], told.pluck(:kind)
    end

    test "with following off nobody is told, then or later" do
      Features.settings = Features.settings.merge(feed: false, organizers: false)
      open_event
      assert_empty told
      Features.settings = nil
      perform_enqueued_jobs { Event.order(:created_at).last.update!(name: "Later") }
      assert_empty told
    ensure
      Features.settings = nil
    end
  end
end
