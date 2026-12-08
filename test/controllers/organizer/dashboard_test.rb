# frozen_string_literal: true

require "test_helper"

module Organizer
  # Organizer mode's entrance: counts, Up next (each event to its own organizer page) and the profile card.
  class DashboardTest < ActionDispatch::IntegrationTest
    teardown { Features.settings = nil }

    def sign_in(user)
      post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
    end

    def new_user(name)
      User.create!(name: name, email_address: "#{name.parameterize}@example.com", password: "password123")
    end

    test "the root of Organizer mode is the dashboard" do
      sign_in users(:organizer_user)

      get organizer_root_path

      assert_response :success
      assert_select "[data-organizer-dashboard]"
    end

    test "pills count the organizer's tournaments, leagues and circuits and lead to their lists" do
      organizer = users(:organizer_user)
      sign_in organizer

      get organizer_root_path

      tournaments = Tournament.staffed_by(organizer).where.not(state: :canceled).count
      leagues = League.staffed_by(organizer).where.not(state: :canceled).count
      circuits = Circuit.for_organizer(organizer.event_organizer).count
      assert_select "a[data-dashboard-pill=tournaments][href=?]", organizer_tournaments_path, text: /#{tournaments}/
      assert_select "a[data-dashboard-pill=leagues][href=?]", organizer_leagues_path, text: /#{leagues}/
      assert_select "a[data-dashboard-pill=circuits][href=?]", organizer_circuits_path, text: /#{circuits}/
    end

    test "Up next opens each event's own organizer page, soonest first, finished ones left out" do
      events(:small_tournament).update_columns(start_time: 1.day.from_now) # rubocop:disable Rails/SkipsModelValidations
      events(:finished_tournament).update_columns(start_time: 2.hours.from_now) # rubocop:disable Rails/SkipsModelValidations
      sign_in users(:organizer_user)

      get organizer_root_path

      hrefs = css_select("[data-dashboard-up-next] a[data-event]").pluck("href")
      assert_equal 5, hrefs.size
      assert_equal organizer_tournament_path(events(:small_tournament)), hrefs.first
      assert_not_includes hrefs, organizer_tournament_path(events(:finished_tournament))
    end

    test "each Up next card shows its state, its players and the next step" do
      event = events(:small_tournament)
      event.update!(maximum_participants: 32)
      event.update_columns(start_time: 1.hour.from_now, state: Tournament.states[:registration_open]) # rubocop:disable Rails/SkipsModelValidations
      enrolled = event.event_participants.enrolled.count
      sign_in users(:organizer_user)

      get organizer_root_path

      assert_select "a[data-event=?]", event.id do
        assert_select ".od2-state[data-tone=registration_open]", text: "Open"
        assert_select "[data-players]", text: %r{#{enrolled}/32 players}
        assert_select "[data-next-step]", text: /Next: close registration/
      end
      assert_select "li.od-now a[data-event=?]", event.id
    end

    test "another organizer's events are not shown" do
      other = new_user("Other Organizer")
      other.initialize_organizer
      sign_in other

      get organizer_root_path

      assert_select "a[data-dashboard-pill=tournaments]", text: /0/
      assert_select "[data-dashboard-up-next] a[data-event]", count: 0
    end

    test "a paused module has no pill" do
      Features.settings = Features::NAMES.index_with(true).merge(circuits: false)
      sign_in users(:organizer_user)

      get organizer_root_path

      assert_select "a[data-dashboard-pill=circuits]", count: 0
      assert_select "a[data-dashboard-pill=tournaments]"
    end

    test "staff who organize nothing see the events they work, with nothing to create" do
      judge = new_user("Floor Judge")
      EventStaff.create!(event: events(:small_tournament), user: judge, role: "judge")
      sign_in judge

      get organizer_root_path

      assert_response :success
      worked = organizer_tournament_path(events(:small_tournament))
      assert_select "[data-dashboard-up-next] a[data-event][href=?]", worked
      assert_select "a[data-dashboard-pill]", count: 0
      assert_select "[data-dashboard-profile]", count: 0
    end

    test "the organizer profile card leads to its editor" do
      sign_in users(:organizer_user)

      get organizer_root_path

      assert_select "[data-dashboard-profile] a[href=?]", edit_organizer_about_path
    end
  end
end
