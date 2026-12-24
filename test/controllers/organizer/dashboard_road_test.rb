# frozen_string_literal: true

require "test_helper"

module Organizer
  # The Road to Euro cards on the Organizer dashboard (owner, 2026-12-16): one with the days left while a finished
  # qualifier waits for its holders, one that says "by hand" for a qualifier played off the site, between the head and
  # the notes bar.
  class DashboardRoadTest < ActionDispatch::IntegrationTest
    setup { travel_to Time.zone.local(2026, 12, 16, 18, 0) }
    teardown { Features.settings = nil }

    test "the owner sees the gold card with the days left and the way to the holders card" do
      event = finished_qualifier
      sign_in users(:organizer_user)
      get organizer_root_path

      assert_select "section.rd-due[data-road-due=due]", 1 do
        assert_select ".rd-due-tx b", text: /#{Regexp.escape(event.name)}/
        assert_select ".rd-due-tx small", text: /Wednesday 23 Dec/
        assert_select ".rd-due-left b", text: "7"
        assert_select "a[data-road-due-go][href=?]", edit_organizer_tournament_path(event, anchor: "road-tickets")
      end
    end

    test "a staff organizer sees it, a judge does not" do
      event = finished_qualifier
      staff_organizer = staff(event, "organizer")
      judge = staff(event, "judge")

      sign_in staff_organizer
      get organizer_root_path
      assert_select "[data-road-due=due]", 1

      delete session_path
      sign_in judge
      get organizer_root_path
      assert_response :success
      assert_select "[data-dashboard-head]", 1
      assert_select "[data-road-due]", 0
    end

    test "an amber card for a past qualifier never finished on the site" do
      event = qualifier(:registration_open)
      event.update_columns(start_time: 3.days.ago, end_time: 2.days.ago) # rubocop:disable Rails/SkipsModelValidations
      sign_in users(:organizer_user)
      get organizer_root_path

      assert_select "section.rd-due.rd-due-out[data-road-due=by_hand]", 1 do
        assert_select "a[data-road-due-go][href=?]", edit_organizer_tournament_path(event, anchor: "road-tickets")
        assert_select ".rd-due-left", 1
      end
    end

    test "after Grindin's pick with a ticket still empty the card stays without the days box" do
      event = finished_qualifier
      event.road_tickets.create!(event_participant: event.event_participants.first, number: 1)
      event.update_columns(road_auto_given_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
      sign_in users(:organizer_user)
      get organizer_root_path

      assert_select "[data-road-due=left]", 1 do
        assert_select ".rd-due-left", 0
        assert_select ".rd-due-tx b", text: /but 1 is still empty/
        assert_select ".rd-due-tx", text: /not enough players/, count: 0 # true only if nobody emptied it since
      end
    end

    test "no card once every ticket has a holder, for draft, canceled or taken-off qualifiers, or the module off" do
      full = finished_qualifier
      full.event_participants.first(2).each_with_index do |entry, i|
        full.road_tickets.create!(event_participant: entry, number: i + 1)
      end
      %i[draft canceled].each do |state|
        qualifier(state).update_columns(start_time: 3.days.ago, end_time: 2.days.ago) # rubocop:disable Rails/SkipsModelValidations
      end
      finished_qualifier.update_columns(road_excluded: true) # rubocop:disable Rails/SkipsModelValidations
      sign_in users(:organizer_user)
      get organizer_root_path
      assert_select "[data-road-due]", 0

      finished_qualifier
      Features.settings = Features.launch
      get organizer_root_path
      assert_select "[data-road-due]", 0
    end

    test "the dashboard's other parts stay, in order, with the card between the head and the notes" do
      finished_qualifier
      sign_in users(:organizer_user)
      get organizer_root_path

      parts = css_select("[data-dashboard-head], [data-road-due], [data-dashboard-notes], [data-dashboard-events], " \
                         "[data-dashboard-circuits]")
      order = parts.map { |node| node.attributes.keys.grep(/\Adata-(dashboard|road)/).first }
      assert_equal %w[data-dashboard-head data-road-due data-dashboard-notes data-dashboard-events
                      data-dashboard-circuits], order
    end

    private

    def sign_in(user)
      post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
    end

    def staff(event, role)
      user = User.create!(name: "Road #{role}", email_address: "road-dash-#{role}@example.com", password: "password123")
      event.event_staff.create!(user: user, role: role)
      user
    end

    def qualifier(state)
      event = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer), state: state)
      event.update_column(:road_ticket_count, 2) # rubocop:disable Rails/SkipsModelValidations
      event.reload
    end

    def finished_qualifier
      event = qualifier(:finished)
      event.update_columns(road_due_at: 7.days.from_now, road_notified_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
      event
    end
  end
end
