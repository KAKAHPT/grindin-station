# frozen_string_literal: true

require "test_helper"

module Road
  module Tickets
    # Nobody picked in 7 days: Grindin gives the empty tickets by the final standings (owner, 2026-12-16).
    class AutoGiveTest < ActiveSupport::TestCase
      setup do
        @event = qualifier(players: 8, tickets: 2)
        @entries = @event.event_participants.order(:final_position).to_a
        @first, @second, @third = @entries
      end

      teardown { Features.settings = nil }

      test "passes over a player holding a ticket elsewhere and tells the organizers" do
        hold_elsewhere(@first)

        given =
          assert_difference("AuditEvent.where(action: 'road_tickets_auto_given').count", 1) do
            AutoGive.call(@event)
          end

        assert_equal [@second.id, @third.id], given.map(&:event_participant_id)
        @event.reload
        assert_equal([[1, @second.id], [2, @third.id]], @event.road_tickets.map do |t|
          [t.number, t.event_participant_id]
        end)
        assert_equal [nil], @event.road_tickets.map(&:given_by_id).uniq
        assert @event.road_auto_given_at
        assert_equal [@first.id], @event.road_passed_over_ids
        audit = AuditEvent.where(action: "road_tickets_auto_given").last
        assert_nil audit.actor_user_id
        assert_equal [@first.id], audit.data["passed_over"]
        assert_equal({ "1" => @second.id, "2" => @third.id }, audit.data["holders"])
        notice = Notification.find_by!(kind: "road_tickets_auto_given", user: users(:organizer_user))
        text = ApplicationController.helpers.notification_text(notice)
        assert_includes text, "#{@second.player.name} (2nd) and #{@third.player.name} (3rd)"
        assert_includes text, "#{@first.player.name} already had a ticket."
      end

      test "the organizer's own ticket stays and only the empty one is filled" do
        @event.road_tickets.create!(event_participant: @third, number: 1, given_by: users(:organizer_user))

        AutoGive.call(@event)

        assert_equal([[1, @third.id], [2, @first.id]],
                     @event.reload.road_tickets.map { |t| [t.number, t.event_participant_id] })
        assert_equal users(:organizer_user).id, @event.road_tickets.first.given_by_id
        assert_empty @event.road_passed_over_ids
      end

      test "a ticket of a qualifier taken off or canceled does not pass a player over" do
        hold_elsewhere(@first) { |other| other.update_column(:road_excluded, true) } # rubocop:disable Rails/SkipsModelValidations
        hold_elsewhere(@second) { |other| other.update_column(:state, "canceled") } # rubocop:disable Rails/SkipsModelValidations

        AutoGive.call(@event)

        assert_equal [@first.id, @second.id], @event.reload.road_tickets.map(&:event_participant_id)
      end

      test "a guest is never passed over for a ticket elsewhere" do
        guest = @event.event_participants.create!(player_name: "Convidado", accepted_terms: true)
        @event.event_participants.update_all(final_position: nil) # rubocop:disable Rails/SkipsModelValidations
        guest.update_column(:final_position, 1) # rubocop:disable Rails/SkipsModelValidations
        @second.update_column(:final_position, 2) # rubocop:disable Rails/SkipsModelValidations
        other = qualifier(players: 0, tickets: 1)
        other.road_tickets.create!(
          event_participant: other.event_participants.create!(player: guest.player, accepted_terms: true), number: 1
        )

        AutoGive.call(@event)

        assert_equal [guest.id, @second.id], @event.reload.road_tickets.map(&:event_participant_id)
      end

      test "the waiting list and players without a final place never get one" do
        @event.event_participants.update_all(final_position: nil) # rubocop:disable Rails/SkipsModelValidations
        @first.update_columns(final_position: 1, waitlisted: true) # rubocop:disable Rails/SkipsModelValidations
        @third.update_column(:final_position, 2) # rubocop:disable Rails/SkipsModelValidations

        AutoGive.call(@event)

        assert_equal [@third.id], @event.reload.road_tickets.map(&:event_participant_id)
        assert @event.road_auto_given_at, "still marked given with a ticket left empty"
        assert_nil AutoGive.call(@event).presence, "a second call does nothing"
        assert_equal 1, Notification.where(kind: "road_tickets_auto_given", user: users(:organizer_user)).count
      end

      test "nothing before the deadline, with the module off, or when every ticket has a holder" do
        @event.update_columns(road_due_at: 1.hour.from_now) # rubocop:disable Rails/SkipsModelValidations
        assert_empty AutoGive.call(@event)
        @event.update_columns(road_due_at: 1.hour.ago) # rubocop:disable Rails/SkipsModelValidations
        Features.settings = Features.launch
        assert_empty AutoGive.call(@event)
        Features.settings = nil
        @event.road_tickets.create!(event_participant: @first, number: 1)
        @event.road_tickets.create!(event_participant: @second, number: 2)
        assert_empty AutoGive.call(@event)
        assert_nil @event.reload.road_auto_given_at
      end

      private

      def qualifier(players:, tickets:)
        event = TournamentBuilder.build(players: players, organizer: event_organizers(:standard_organizer),
                                        state: :finished)
        event.update!(road_ticket_count: tickets)
        event.event_participants.order(:created_at).each_with_index do |entry, i|
          entry.update_column(:final_position, i + 1) # rubocop:disable Rails/SkipsModelValidations
        end
        event.update_columns(road_due_at: 1.minute.ago) # rubocop:disable Rails/SkipsModelValidations
        event
      end

      def hold_elsewhere(entry)
        other = qualifier(players: 0, tickets: 1)
        entry_there = other.event_participants.create!(player: entry.player, accepted_terms: true)
        other.road_tickets.create!(event_participant: entry_there, number: 1)
        yield other if block_given?
      end
    end
  end
end
