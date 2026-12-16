# frozen_string_literal: true

require "test_helper"

module Organizer
  # Organizer mode's entrance, owner's option A of the TopDeck-like panel (2026-12-16): the head (logo, name, place and
  # counts to the profile editor; the view switch and Create), the notices bar, every event still to come in one table
  # (each row to its own organizer page), the finished ones behind Archived, and the circuits.
  class DashboardTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
    teardown { Features.settings = nil }

    def sign_in(user)
      post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
    end

    def new_user(name)
      User.create!(name: name, email_address: "#{name.parameterize}@example.com", password: "password123")
    end

    def rows(part = :upcoming) = css_select("[data-dashboard-part=#{part}] tbody tr[data-event]")

    def tournament(state, start:, players: 4)
      event = TournamentBuilder.build(players: players, organizer: event_organizers(:standard_organizer), state: state)
      event.update_columns(start_time: start, end_time: start + 6.hours) # rubocop:disable Rails/SkipsModelValidations
      event
    end

    test "the root of Organizer mode is the dashboard" do
      sign_in users(:organizer_user)

      get organizer_root_path

      assert_response :success
      assert_select "[data-organizer-dashboard]"
    end

    test "the head's name and counts lead to the profile editor, with no pencil and no figures" do
      organizer = users(:organizer_user)
      sign_in organizer

      get organizer_root_path

      tournaments = Tournament.staffed_by(organizer).where.not(state: :canceled).count
      circuits = Circuit.for_organizer(organizer.event_organizer).count
      assert_select "[data-dashboard-head] a[data-dashboard-profile][href=?]", edit_organizer_about_path do
        assert_select ".odt-org-name", text: organizer.event_organizer.name
        assert_select "[data-dashboard-pill=tournaments] b", text: tournaments.to_s
        assert_select "[data-dashboard-pill=circuits] b", text: circuits.to_s
      end
      assert_select "[data-dashboard-counters]", count: 0
      assert_select ".od3-edit", count: 0
    end

    test "the head holds List · Calendar · Week and Create, which opens the three kinds" do
      sign_in users(:organizer_user)

      get organizer_root_path

      assert_select "[data-dashboard-head] [data-dashboard-views] button[data-view-pick]", 3
      assert_select "[data-dashboard-head] button[data-view-pick=list][aria-pressed=true]"
      assert_select "[data-dashboard-head] details[data-dashboard-create][data-controller=seat-menu]", 1 do
        assert_select "summary", text: /Create/
        assert_select "a[data-create-kind=tournaments][href=?]", new_organizer_tournament_path
        assert_select "a[data-create-kind=leagues][href=?]", new_organizer_league_path
        assert_select "a[data-create-kind=circuits][href=?]", new_organizer_circuit_path
      end
    end

    test "the table lists every event still to come, soonest first, each to its own organizer page" do
      soon = tournament(:registration_open, start: 1.hour.from_now)
      later = tournament(:draft, start: 40.days.from_now)
      done = tournament(:finished, start: 2.hours.from_now)
      sign_in users(:organizer_user)

      get organizer_root_path

      ids = rows.pluck("data-event")
      assert_includes ids, soon.id
      assert_includes ids, later.id
      assert_not_includes ids, done.id
      assert_operator ids.index(soon.id), :<, ids.index(later.id)
      upcoming = Tournament.staffed_by(users(:organizer_user)).where.not(state: %i[finished canceled]).count +
                 League.staffed_by(users(:organizer_user)).where.not(state: %i[finished canceled]).count
      assert_equal upcoming, ids.size, "every event to come, not five"
      assert_select "tr[data-event=?] a[data-event-name][href=?]", soon.id, organizer_tournament_path(soon)
    end

    test "a row shows the date on one line, registered with the waiting list, the state and the next step" do
      event = tournament(:registration_open, start: Time.zone.local(2027, 3, 12, 10), players: 14)
      event.update!(maximum_participants: 32, address: "Rua Augusta 1, Lisboa")
      waiting = event.event_participants.create!(player_name: "Wait", player_email: "wait@example.com",
                                                 accepted_terms: true)
      waiting.update_columns(waitlisted: true) # rubocop:disable Rails/SkipsModelValidations
      sign_in users(:organizer_user)

      get organizer_root_path

      assert_select "tr[data-event=?]", event.id do
        assert_select "a[data-event-name] b", text: event.name
        assert_select "a[data-event-name] span", text: /Lisboa/
        assert_select "td[data-col=date]", text: "12 Mar 2027 · 10:00"
        assert_select "td[data-col=registered] [data-players] b", text: "14/32"
        assert_select "td[data-col=registered] small", text: "+1 waiting"
        assert_select "td[data-col=state] .odt-state[data-tone=open]", text: "Registration open"
        assert_select "td[data-col=next] a[data-next-step][href=?]", organizer_tournament_path(event),
                      text: "Close registration ›"
        assert_select "details[data-dashboard-row-menu] .seat-menu-panel" do
          assert_select "a[href=?]", organizer_tournament_path(event), text: "Manage"
          assert_select "a[data-public-page][href=?]", play_event_path(event.slug)
        end
      end
    end

    test "a tournament in play shows its round; a draft has no public page in its menu" do
      live = tournament(:swiss, start: 1.hour.ago)
      live.rounds.create!(type: SwissRound, number: 1, published: true)
      draft = tournament(:draft, start: 3.days.from_now)
      sign_in users(:organizer_user)

      get organizer_root_path

      assert_select "tr[data-event=?][data-state=live] .odt-state[data-tone=live]", live.id, text: "In play · Round 1"
      assert_select "tr[data-event=?] [data-public-page]", draft.id, count: 0
      assert_select "tr[data-event=?][data-state=draft]", draft.id
    end

    test "the tools: search, State, Type and Date menus, Archived, Export and Columns" do
      tournament(:finished, start: 2.days.ago)
      sign_in users(:organizer_user)

      get organizer_root_path

      assert_select "[data-dashboard-tools]" do
        assert_select "input[type=search][data-dashboard-table-target=search]"
        assert_select "input[type=search] + kbd", count: 0
        assert_select "details[data-dashboard-filter=state] button[data-filter-value]", 5
        assert_select "details[data-dashboard-filter=kind] button[data-filter-value]", 3
        assert_select "details[data-dashboard-filter=date] button[data-filter-value]", 6
        assert_select "button[data-dashboard-archive][aria-pressed=false] small", text: /\A\d+\z/
        assert_select "a[data-dashboard-export][href=?]", organizer_dashboard_export_path
        assert_select "details[data-dashboard-columns] input[type=checkbox][data-column]", 5
      end
      assert_select "[data-dashboard-events] .odt-segment, [data-dashboard-events] [data-dashboard-past]", count: 0
    end

    test "Archived holds the finished and canceled ones, newest first, hidden until asked for" do
      old = tournament(:finished, start: 30.days.ago)
      recent = tournament(:canceled, start: 2.days.ago)
      sign_in users(:organizer_user)

      get organizer_root_path

      assert_select "[data-dashboard-part=archived][hidden]"
      ids = rows(:archived).pluck("data-event")
      assert_operator ids.index(recent.id), :<, ids.index(old.id)
      assert_select "tr[data-event=?] .odt-state[data-tone=finished]", old.id, text: "Finished"
      assert_select "tr[data-event=?] .odt-state[data-tone=canceled]", recent.id, text: "Canceled"
      assert_select "[data-dashboard-part=archived] th[data-sort=date][aria-sort=descending]"
    end

    test "with leagues paused there is no Type column or menu" do
      Features.settings = Features::NAMES.index_with(true).merge(leagues: false)
      sign_in users(:organizer_user)

      get organizer_root_path

      assert_select "[data-dashboard-filter=kind]", count: 0
      assert_select "[data-col=kind]", count: 0
      assert_select "input[data-column=kind]", count: 0
      assert_select "tr[data-kind=league]", count: 0
    end

    test "the circuits card lists each circuit with its dates, events, players and state" do
      circuit = circuits(:standard_circuit)
      sign_in users(:organizer_user)

      get organizer_root_path

      assert_select "[data-dashboard-circuits] tr[data-circuit=?]", circuit.id.to_s do
        assert_select "a[href=?]", organizer_circuit_path(circuit), text: circuit.name
        assert_select "[data-circuit-events]", text: /\d+ events?/
        assert_select "[data-circuit-players]", text: /\d+ players?/
      end
    end

    test "with circuits paused there is no circuits card and no pill" do
      Features.settings = Features::NAMES.index_with(true).merge(circuits: false)
      sign_in users(:organizer_user)

      get organizer_root_path

      assert_select "[data-dashboard-circuits]", count: 0
      assert_select "[data-dashboard-pill=circuits]", count: 0
      assert_select "[data-dashboard-pill=tournaments]"
    end

    test "another organizer's events are not shown" do
      other = new_user("Other Organizer")
      other.initialize_organizer
      sign_in other

      get organizer_root_path

      assert_select "[data-dashboard-pill=tournaments] b", text: "0"
      assert_select "tr[data-event]", count: 0
      assert_select "[data-dashboard-nothing]"
      assert_select "[data-dashboard-circuits]", count: 0
    end

    test "staff who organize nothing see the events they work, with nothing to create" do
      judge = new_user("Floor Judge")
      EventStaff.create!(event: events(:small_tournament), user: judge, role: "judge")
      sign_in judge

      get organizer_root_path

      assert_response :success
      assert_select "tr[data-event] a[data-event-name][href=?]", organizer_tournament_path(events(:small_tournament))
      assert_select "[data-dashboard-pill]", count: 0
      assert_select "[data-dashboard-profile]", count: 0
      assert_select "[data-dashboard-create]", count: 0
      assert_select "[data-dashboard-head] [data-dashboard-views]"
    end
  end
end
