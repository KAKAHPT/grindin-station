# frozen_string_literal: true

require "test_helper"

module Eurostaff
  class EventTicketsControllerTest < ActionDispatch::IntegrationTest
    include EuroTickets

    setup do
      @final = euro_final_to(users(:player_one))
      @spain = euro_country_to(users(:player_two), country: "ES")
      @catalunya = euro_regional_to(users(:player_three), parent: @spain)
      euro_seats(100)
      euro_pool("ES", 30)
      @catalunya.update!(tickets: 10)
      @entry = euro_finished(@catalunya, tickets: 2)
      @placed = euro_placed(@entry)
    end

    test "the event's TO sees the standings with the first players ticked and gives the tickets" do
      euro_sign_in users(:player_three)
      get eurostaff_events_path
      assert_select "[data-euro-entry-acts='#{@entry.id}'] a[data-euro-give-link]"

      get eurostaff_event_give_path(@entry)
      assert_response :success
      assert_select "[data-euro-figure='left'] b", text: /2/
      assert_select "li[data-euro-pick]", count: 6
      assert_select "input[name='participant_ids[]'][checked]", count: 2
      assert_select "li[data-euro-pick='#{@placed[0].id}'] input[checked]"
      assert_select "li[data-euro-pick='#{@placed[1].id}'] input[checked]"

      post eurostaff_event_give_path(@entry), params: { participant_ids: [@placed[0].id, @placed[2].id] }
      assert_redirected_to eurostaff_event_give_path(@entry)
      assert_equal [@placed[0].player_id, @placed[2].player_id].sort, @entry.player_tickets.given.pluck(:player_id).sort
      follow_redirect!
      assert_select "[data-euro-give]", count: 0
      assert_select "[data-euro-event-tickets] [data-euro-ticket]", count: 2
    end

    test "too many ticks or nobody ticked is refused with the reason" do
      euro_sign_in users(:player_three)
      post eurostaff_event_give_path(@entry), params: { participant_ids: @placed.first(3).map(&:id) }
      assert_redirected_to eurostaff_event_give_path(@entry)
      assert_equal I18n.t("euro.refused.too_many", count: 1), flash[:alert]
      post eurostaff_event_give_path(@entry)
      assert_equal I18n.t("euro.refused.nobody_picked"), flash[:alert]
      assert_equal 0, Euro::Ticket.count
    end

    test "a player who already holds a ticket cannot be ticked" do
      other = euro_finished(@catalunya, tickets: 1)
      shared = other.event.event_participants.order(:final_position).first
      shared.update_columns(player_id: @placed[0].player_id) # rubocop:disable Rails/SkipsModelValidations
      euro_give(other, :player_three, shared)

      euro_sign_in users(:player_three)
      get eurostaff_event_give_path(@entry)
      assert_select "li[data-euro-pick='#{@placed[0].id}'][data-held='true'] input[disabled]"
      assert_select "input[name='participant_ids[]'][checked]", count: 2
      assert_select "li[data-euro-pick='#{@placed[2].id}'] input[checked]"
    end

    test "an accepted event with tickets on their way is never listed as a request to answer" do
      euro_give(@entry, :player_three, @placed[0])
      euro_qualified(@entry, :player_three, place: 2)
      euro_sign_in users(:player_one)
      get eurostaff_events_path
      assert_select "[data-euro-waiting] [data-euro-entry]", count: 0
      assert_select "[data-euro-circuit] [data-euro-entry='#{@entry.id}']" do
        assert_select "[data-euro-tickets] b", text: "2"
        assert_select "[data-euro-given] b", text: "2"
        assert_select "[data-euro-left] b", text: "0"
      end
      assert_select "[data-euro-entry-acts='#{@entry.id}']", count: 0
      assert_select "aside a[href='#{eurostaff_qualified_path}'] .eu-count", text: "1"

      euro_sign_in users(:player_three)
      get eurostaff_events_path
      assert_select "[data-euro-mine] [data-euro-entry]", count: 0
    end

    test "closing returns the tickets not given" do
      euro_give(@entry, :player_three, @placed[0])
      euro_sign_in users(:player_three)
      patch eurostaff_event_close_path(@entry)
      assert_redirected_to eurostaff_event_give_path(@entry)
      assert_equal 1, @entry.reload.tickets
    end

    test "only the event's own TO opens the give page; the others do not" do
      euro_sign_in users(:player_two)
      get eurostaff_event_give_path(@entry)
      assert_response :not_found
      post eurostaff_event_give_path(@entry), params: { participant_ids: [@placed[0].id] }
      assert_equal I18n.t("euro.refused.not_allowed"), flash[:alert]
      assert_equal 0, Euro::Ticket.count

      euro_sign_in users(:player_six)
      get eurostaff_event_give_path(@entry)
      assert_response :not_found
    end

    test "the Final TO lowers an event's tickets, never below the given ones, and nobody else can" do
      euro_give(@entry, :player_three, @placed[0])
      euro_sign_in users(:player_one)
      get eurostaff_events_path
      assert_select "[data-euro-entry-acts='#{@entry.id}'] form[data-euro-lower-form]"
      patch eurostaff_event_lower_path(@entry), params: { entry: { tickets: 0 } }
      assert_equal I18n.t("euro.refused.below_given", count: 1), flash[:alert]
      patch eurostaff_event_lower_path(@entry), params: { entry: { tickets: 1 } }
      assert_redirected_to eurostaff_events_path
      assert_equal 1, @entry.reload.tickets

      euro_sign_in users(:player_two)
      patch eurostaff_event_lower_path(@entry), params: { entry: { tickets: 1 } }
      assert_equal I18n.t("euro.refused.not_allowed"), flash[:alert]
    end
  end
end
