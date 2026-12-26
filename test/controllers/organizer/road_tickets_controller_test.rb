# frozen_string_literal: true

require "test_helper"

module Organizer
  # The holders card on a qualifier's Settings tab (owner, 2026-12-16): the organizers pick who got each ticket.
  class RoadTicketsControllerTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength -- one card, all its states
    setup do
      @event = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer), state: :finished)
      @event.update!(road_ticket_count: 2)
      @entries = @event.event_participants.order(:created_at).to_a
      @entries.each_with_index { |entry, i| entry.update_column(:final_position, i + 1) } # rubocop:disable Rails/SkipsModelValidations
    end

    teardown { Features.settings = nil }

    test "the organizer saves the holders and goes back to the card" do
      sign_in users(:organizer_user)
      patch road_tickets_organizer_tournament_path(@event),
            params: { holders: { "1" => @entries[1].id, "2" => @entries[2].id } }
      assert_redirected_to edit_organizer_tournament_path(@event, anchor: "road-tickets")
      assert_equal I18n.t("road.holders.saved"), flash[:notice]
      assert_equal [@entries[1].id, @entries[2].id], @event.road_tickets.map(&:event_participant_id)
    end

    test "a refusal comes back as an alert and changes nothing" do
      sign_in users(:organizer_user)
      patch road_tickets_organizer_tournament_path(@event),
            params: { holders: { "1" => @entries[1].id, "2" => @entries[1].id } }
      assert_redirected_to edit_organizer_tournament_path(@event, anchor: "road-tickets")
      assert_equal I18n.t("road.holders.refused.twice"), flash[:alert]
      assert_empty @event.road_tickets
    end

    test "the card remembers whether Grindin had given the tickets; a page opened before is told to look again" do
      sign_in users(:organizer_user)
      get edit_organizer_tournament_path(@event)
      assert_select "form[action=?] input[type=hidden][name=seen][value='']",
                    road_tickets_organizer_tournament_path(@event)

      @event.update_columns(road_auto_given_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
      @event.road_tickets.create!(event_participant: @entries[0], number: 1)
      patch road_tickets_organizer_tournament_path(@event), params: { seen: "", holders: { "1" => "", "2" => "" } }
      assert_equal I18n.t("road.holders.refused.changed"), flash[:alert]
      assert_equal [@entries[0].id], @event.road_tickets.reload.map(&:event_participant_id)
    end

    test "a judge whose state change is refused never sees the holders card" do
      user = staff_member("judge")
      sign_in user
      patch organizer_tournament_path(@event), params: { tournament: { state: "swiss" } } # refused, still listed
      assert_redirected_to organizer_tournament_path(@event)
      follow_redirect!
      assert_select "[data-road-holders]", 0
    end

    test "a judge and a scorekeeper of the event cannot save" do
      %w[judge scorekeeper].each do |role|
        user = staff_member(role)
        sign_in user
        patch road_tickets_organizer_tournament_path(@event), params: { holders: { "1" => @entries[0].id } }
        assert_redirected_to organizer_root_url
        assert_empty @event.road_tickets.reload
        delete session_path
      end
    end

    test "another organizer cannot save" do
      other = User.create!(name: "Other organizer", email_address: "other-road@example.com", password: "password123")
      EventOrganizer.create!(user: other)
      sign_in other
      patch road_tickets_organizer_tournament_path(@event), params: { holders: { "1" => @entries[0].id } }
      assert_redirected_to organizer_root_url
      assert_empty @event.road_tickets.reload
    end

    test "a tournament taken off the Road shows no card and cannot be saved" do
      @event.update_column(:road_excluded, true) # rubocop:disable Rails/SkipsModelValidations
      sign_in users(:organizer_user)
      get edit_organizer_tournament_path(@event)
      assert_select "[data-road-holders]", false
      patch road_tickets_organizer_tournament_path(@event), params: { holders: { "1" => @entries[0].id } }
      assert_equal I18n.t("road.holders.refused.not_open"), flash[:alert]
      assert_empty @event.road_tickets.reload
    end

    test "a qualifier never finished on the site is filled in by hand once its last day has passed" do
      @event.update_columns(state: Tournament.states[:registration_closed], start_time: 3.days.ago, # rubocop:disable Rails/SkipsModelValidations
                            end_time: 3.days.ago)
      @event.event_participants.update_all(final_position: nil) # rubocop:disable Rails/SkipsModelValidations
      sign_in users(:organizer_user)
      get edit_organizer_tournament_path(@event)
      assert_select "[data-road-by-hand]"
      assert_select "[data-road-fine]", false
      assert_select "select[name='holders[1]']"
      assert_select "[data-road-line]", text: /#{I18n.t('road.line.none_yet')}/
    end

    test "with the module off the address is not found" do
      Features.settings = Features.launch
      sign_in users(:organizer_user)
      patch road_tickets_organizer_tournament_path(@event), params: { holders: { "1" => @entries[0].id } }
      assert_response :not_found
    end

    test "the card: one select per ticket in the standings' order, the help with the deadline and the note" do
      @event.update_columns(road_due_at: Time.zone.local(2026, 12, 23, 18, 40)) # rubocop:disable Rails/SkipsModelValidations
      sign_in users(:organizer_user)
      get edit_organizer_tournament_path(@event)
      assert_select "section#road-tickets[data-road-holders]" do
        assert_select "form[action=?]", road_tickets_organizer_tournament_path(@event)
        assert_select "select[name='holders[1]'] option", 5
        assert_select "select[name='holders[2]'] option:first-child[value='']", text: I18n.t("road.holders.not_given")
        assert_select "select[name='holders[1]'] option:nth-child(2)[value=?]", @entries[0].id
        assert_select "[data-road-help]", text: /#{I18n.l(Date.new(2026, 12, 23), format: '%A %-d %b')}/
        assert_select "[data-road-fine]"
        assert_select "[data-road-auto]", false
      end
    end

    test "the card's line names the winner and the holders with their places" do
      @event.road_tickets.create!(event_participant: @entries[1], number: 1)
      sign_in users(:organizer_user)
      get edit_organizer_tournament_path(@event)
      assert_select "[data-road-line]", text: /#{@entries[0].player.name}.*#{@entries[1].player.name} \(2nd\)/
      assert_select "select[name='holders[1]'] option[selected][value=?]", @entries[1].id
    end

    test "after Grindin gave them, the gold box replaces the help and names who was passed over" do
      @event.update_columns(road_due_at: 1.day.ago, road_auto_given_at: Time.zone.local(2026, 12, 23, 18, 40), # rubocop:disable Rails/SkipsModelValidations
                            road_passed_over_ids: [@entries[0].id])
      sign_in users(:organizer_user)
      get edit_organizer_tournament_path(@event)
      assert_select "[data-road-auto]", text: /#{@entries[0].player.name} \(1st\)/
      assert_select "[data-road-auto] img[src*='cedh-euro-logo'][width][height]"
      assert_select "[data-road-help]", false
    end

    test "before the end the card says the holders come later" do
      @event.update_columns(state: Tournament.states[:registration_open], start_time: 2.days.from_now) # rubocop:disable Rails/SkipsModelValidations
      sign_in users(:organizer_user)
      get edit_organizer_tournament_path(@event)
      assert_select "[data-road-holders-later]"
      assert_select "[data-road-holders] select", false
    end

    test "no card for a tournament that gives no tickets, nor with the module off" do
      sign_in users(:organizer_user)
      @event.road_tickets.delete_all
      @event.update!(road_ticket_count: nil)
      get edit_organizer_tournament_path(@event)
      assert_select "[data-road-holders]", false

      @event.update!(road_ticket_count: 2)
      Features.settings = Features.launch
      get edit_organizer_tournament_path(@event)
      assert_select "[data-road-holders]", false
    end

    private

    def sign_in(user)
      user.update!(password: "password123")
      post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
    end

    def staff_member(role)
      user = User.create!(name: "Staff #{role}", email_address: "#{role}-road@example.com", password: "password123")
      @event.event_staff.create!(user: user, role: role)
      user
    end
  end
end
