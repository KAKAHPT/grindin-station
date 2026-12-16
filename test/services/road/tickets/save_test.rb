# frozen_string_literal: true

require "test_helper"

module Road
  module Tickets
    # The organizers pick who holds each ticket of a qualifier (owner, 2026-12-16).
    class SaveTest < ActiveSupport::TestCase # rubocop:disable Metrics/ClassLength -- every refusal and keep rule
      setup do
        @event = TournamentBuilder.build(players: 6, organizer: event_organizers(:standard_organizer), state: :finished)
        @event.update!(road_ticket_count: 3)
        @first, @second, @third, @fourth = @event.event_participants.order(:created_at).to_a
        @organizer = users(:organizer_user)
      end

      test "gives the tickets, writes who gave them and audits" do
        assert_difference("AuditEvent.where(action: 'road_tickets_saved').count", 1) do
          Save.call(event: @event, holders: { "1" => @first.id, "2" => @second.id, "3" => @third.id }, by: @organizer)
        end
        assert_equal [@first.id, @second.id, @third.id], @event.road_tickets.reload.map(&:event_participant_id)
        assert(@event.road_tickets.all? { |ticket| ticket.given_by_id == @organizer.id })
        audit = AuditEvent.where(action: "road_tickets_saved").last
        assert_equal({ "1" => @first.id, "2" => @second.id, "3" => @third.id }, audit.data["holders"])
      end

      test "an empty number stays empty and a cleared one is taken back" do
        Save.call(event: @event, holders: { "1" => @first.id, "2" => @second.id, "3" => "" }, by: @organizer)
        assert_equal [1, 2], @event.road_tickets.reload.map(&:number)
        Save.call(event: @event, holders: { "1" => @first.id, "2" => "", "3" => "" }, by: @organizer)
        assert_equal [1], @event.road_tickets.reload.map(&:number)
      end

      test "holders can swap tickets" do
        Save.call(event: @event, holders: { "1" => @first.id, "2" => @second.id }, by: @organizer)
        Save.call(event: @event, holders: { "1" => @second.id, "2" => @first.id }, by: @organizer)
        assert_equal [@second.id, @first.id], @event.road_tickets.reload.map(&:event_participant_id)
      end

      test "a ticket kept as it was keeps who gave it" do
        @event.road_tickets.create!(event_participant: @first, number: 1, given_by: nil)
        Save.call(event: @event, holders: { "1" => @first.id, "2" => @second.id }, by: @organizer)
        tickets = @event.road_tickets.reload
        assert tickets.first.given_by_grindin?
        assert_equal @organizer.id, tickets.second.given_by_id
      end

      # Final review, 2026-12-16: a card left open across Grindin's hourly pick must not wipe it on save.
      test "a holders page opened before Grindin gave the tickets is refused, and Grindin's pick stays" do
        @event.road_tickets.create!(event_participant: @second, number: 2)
        @event.update_columns(road_auto_given_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
        stale = { "1" => @first.id, "2" => "", "3" => "" }

        error = assert_raises(Refused) { Save.call(event: @event, holders: stale, by: @organizer, seen: "") }
        assert_equal :changed, error.reason
        assert_equal [@second.id], @event.road_tickets.reload.map(&:event_participant_id)

        Save.call(event: @event, holders: stale, by: @organizer, seen: @event.reload.road_auto_given_at.to_i.to_s)
        assert_equal [@first.id], @event.road_tickets.reload.map(&:event_participant_id)
      end

      test "saving again keeps the date of every ticket that did not change" do
        Save.call(event: @event, holders: { "1" => @first.id, "2" => @second.id }, by: @organizer)
        before = @event.road_tickets.reload.to_h { |ticket| [ticket.number, ticket.created_at] }

        travel 1.day do
          Save.call(event: @event, holders: { "1" => @first.id, "2" => @third.id }, by: @organizer)
        end

        after = @event.road_tickets.reload.index_by(&:number)
        assert_equal before[1], after[1].created_at
        assert_operator after[2].created_at, :>, before[2]
      end

      test "refuses the same player twice" do
        error =
          assert_raises(Refused) do
            Save.call(event: @event, holders: { "1" => @first.id, "2" => @first.id }, by: @organizer)
          end
        assert_equal :twice, error.reason
        assert_empty @event.road_tickets.reload
      end

      test "refuses a player of another event and the waiting list" do
        other = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
        error =
          assert_raises(Refused) do
            Save.call(event: @event, holders: { "1" => other.event_participants.first.id }, by: @organizer)
          end
        assert_equal :not_in_event, error.reason

        @fourth.update_column(:waitlisted, true) # rubocop:disable Rails/SkipsModelValidations
        error = assert_raises(Refused) { Save.call(event: @event, holders: { "1" => @fourth.id }, by: @organizer) }
        assert_equal :not_in_event, error.reason
      end

      test "refuses a number above the tickets" do
        error = assert_raises(Refused) { Save.call(event: @event, holders: { "4" => @first.id }, by: @organizer) }
        assert_equal :too_many, error.reason
        error = assert_raises(Refused) { Save.call(event: @event, holders: { "0" => @first.id }, by: @organizer) }
        assert_equal :too_many, error.reason
      end

      test "refuses before the tournament is over" do
        @event.update_columns(state: Tournament.states[:swiss], start_time: 1.hour.from_now) # rubocop:disable Rails/SkipsModelValidations
        error = assert_raises(Refused) { Save.call(event: @event, holders: { "1" => @first.id }, by: @organizer) }
        assert_equal :not_open, error.reason
      end

      test "a qualifier never finished on the site opens once its start date has passed" do
        @event.update_columns(state: Tournament.states[:registration_closed], start_time: 2.days.ago, # rubocop:disable Rails/SkipsModelValidations
                              end_time: 2.days.ago)
        assert Road::Tickets.open?(@event.reload)
        Save.call(event: @event, holders: { "1" => @first.id }, by: @organizer)
        assert_equal 1, @event.road_tickets.reload.size
      end

      test "the choices: final places first in order, then the others by name, never the waiting list" do
        @event.event_participants.update_all(final_position: nil) # rubocop:disable Rails/SkipsModelValidations
        @third.update_column(:final_position, 1) # rubocop:disable Rails/SkipsModelValidations
        @first.update_column(:final_position, 2) # rubocop:disable Rails/SkipsModelValidations
        @fourth.update_column(:waitlisted, true) # rubocop:disable Rails/SkipsModelValidations
        choices = Road::Tickets.choices(@event)
        assert_equal [@third, @first], choices.first(2)
        assert_not_includes choices, @fourth
        rest = choices.drop(2).map { |entry| entry.player.name }
        assert_equal rest.sort_by(&:downcase), rest
      end
    end
  end
end
