# frozen_string_literal: true

require "test_helper"

module Circuits
  # Whoever saved a circuit hears under the bell of each event that comes into it, once it is open to everyone.
  class NewEventTest < ActiveSupport::TestCase
    include ActiveJob::TestHelper

    setup do
      @organizer = event_organizers(:standard_organizer)
      @circuit = Circuit.create!(name: "Northern League", event_organizer: @organizer)
      @fan = person("Fan")
      SavedCircuit.create!(user: @fan, circuit: @circuit)
    end

    def person(name, **values)
      User.create!(name: name, email_address: "#{name.downcase}-#{SecureRandom.hex(3)}@example.com",
                   password: "password123", **values)
    end

    def open_event(**values)
      perform_enqueued_jobs do
        Tournament.create!({ name: "Stage 7", event_organizer: @organizer, start_time: 5.days.from_now,
                             end_time: 6.days.from_now }.merge(values))
      end
    end

    def change(event, **values) = perform_enqueued_jobs { event.update!(**values) }

    def told(user = @fan) = Notification.where(user: user, kind: "saved_circuit_event")

    test "an event made in the circuit, or put in it later, tells once" do
      made = open_event(circuit: @circuit)
      put = open_event
      assert_equal [made.id], told.pluck(:subject_id)
      change(put, circuit: @circuit)
      assert_equal [made, put].map(&:id).sort, told.pluck(:subject_id).sort
      change(put, name: "Another name")
      change(put, circuit: nil)
      change(put, circuit: @circuit)
      assert_equal 2, told.count
    end

    test "a draft, an unlisted event and one by invitation wait until they open to everyone" do
      waiting = [{ state: :draft }, { unlisted: true }, { invitation_only: true }]
      events = waiting.map { |values| open_event(circuit: @circuit, **values) }
      assert_empty told
      change(events[0], state: :registration_open)
      change(events[1], unlisted: false)
      change(events[2], invitation_only: false)
      assert_equal events.map(&:id).sort, told.pluck(:subject_id).sort
    end

    test "an event over, or one of an organizer kept off the site, says nothing" do
      open_event(circuit: @circuit, start_time: 3.days.ago, end_time: 2.days.ago)
      @organizer.update!(hidden_by_admin: true)
      open_event(circuit: @circuit)
      assert_empty told
    end

    test "saving a circuit brings no notice of the events it already had" do
      event = open_event(circuit: @circuit)
      late = person("Late")
      SavedCircuit.create!(user: late, circuit: @circuit)
      change(event, unlisted: true)
      change(event, unlisted: false)
      assert_empty told(late)
    end

    test "in another circuit, that one's people hear of it" do
      event = open_event(circuit: @circuit)
      other = Circuit.create!(name: "Atlantic Series", event_organizer: @organizer)
      neighbour = person("Neighbour")
      SavedCircuit.create!(user: neighbour, circuit: other)
      change(event, circuit: other)
      assert_equal [event.id], told(neighbour).pluck(:subject_id)
      assert_equal 1, told.count
    end

    test "an approved request from another organizer tells" do
      theirs = EventOrganizer.create!(user: person("Guest"))
      event = open_event(event_organizer: theirs)
      request = CircuitRequest.create!(circuit: @circuit, event: event, requested_by: theirs.user)
      perform_enqueued_jobs { request.approve!(by: @organizer.user) }
      assert_equal [event.id], told.pluck(:subject_id)
    end

    test "never whoever runs or plays in it, a blocked or a removed account, nor the circuit's organizer" do
      player = person("Player")
      staff = person("Staff")
      quiet = [player, staff, person("Blocked", blocked_at: Time.current),
               person("Removed", anonymized_at: Time.current), @organizer.user]
      quiet.each { |user| SavedCircuit.create!(user: user, circuit: @circuit) }
      event = open_event
      Registrations::Enroll.call(event: event, player: player.player)
      EventStaff.create!(event: event, user: staff, role: "judge")
      change(event, circuit: @circuit)
      assert_equal [@fan.id], Notification.where(kind: "saved_circuit_event").pluck(:user_id)
    end

    test "one notice for somebody who also follows the organizer" do
      Follow.create!(follower: @fan, followed: @organizer.user)
      event = open_event(circuit: @circuit)
      assert_equal [event.id], Notification.where(user: @fan).pluck(:subject_id)
    end

    test "off the site while it joins, then on again: told then, though its followers already knew" do
      event = open_event
      event.update_columns(hidden_by_admin: true, followers_told_at: 1.day.ago) # rubocop:disable Rails/SkipsModelValidations
      change(event, circuit: @circuit)
      assert_empty told
      perform_enqueued_jobs { Events::OnSite.switch(event, on: true) }
      assert_equal [event.id], told.pluck(:subject_id)
    end

    test "with circuits off nobody is told" do
      Features.switch!(:circuits, false)
      open_event(circuit: @circuit)
      assert_empty told
    end
  end
end
