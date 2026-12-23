# frozen_string_literal: true

require "test_helper"

module Organizer
  # Organizer mode's entrance (owner, 2026-12-16 and 2026-12-23): Create and the view switch, the counts, the notices
  # bar, the events still to come in one compact table (the next five, then See all; each row to its own organizer
  # page, the next step in its ⋯ menu), the finished ones behind Archived, and the circuits.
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

    test "the head has no logo or name (the menu has them) and the counts stand over the notices" do
      organizer = users(:organizer_user)
      sign_in organizer

      get organizer_root_path

      tournaments = Tournament.staffed_by(organizer).where.not(state: :canceled).count
      circuits = Circuit.for_organizer(organizer.event_organizer).count
      assert_select "[data-dashboard-head] .odt-logo, [data-dashboard-head] [data-dashboard-pill]", count: 0
      assert_select "[data-dashboard-counts]" do
        assert_select "[data-dashboard-pill=tournaments] b", text: tournaments.to_s
        assert_select "[data-dashboard-pill=circuits] b", text: circuits.to_s
      end
      assert_operator response.body.index("data-dashboard-counts"), :<, response.body.index("data-dashboard-notes")
      assert_select "[data-dashboard-counters]", count: 0
    end

    test "Create comes first in the head, then List · Calendar · Week" do
      sign_in users(:organizer_user)

      get organizer_root_path

      parts = css_select("[data-dashboard-head] > *")
      assert parts.first["data-dashboard-create"], "Create is not at the left"
      assert parts.last["data-dashboard-views"], "the view switch is not at the right"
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

    test "a row shows the date without its year, the state in words, registered with those waiting, and its menu" do
      start = 40.days.from_now.change(hour: 10)
      event = tournament(:registration_open, start: start, players: 14)
      event.update!(maximum_participants: 32, address: "Rua Augusta 1, Lisboa")
      waiting = event.event_participants.create!(player_name: "Wait", player_email: "wait@example.com",
                                                 accepted_terms: true)
      waiting.update_columns(waitlisted: true) # rubocop:disable Rails/SkipsModelValidations
      sign_in users(:organizer_user)

      get organizer_root_path

      assert_select "tr[data-event=?]", event.id do
        assert_select "a[data-event-name] b", text: event.name
        assert_select "td.odt-name .odt-town", text: "Lisboa"
        assert_select "td[data-col=date] .odt-day", text: start.strftime("%-d %b")
        assert_select "td[data-col=date] .odt-hour", text: "· 10:00"
        assert_select "td[data-col=registered] [data-players] b", text: "14/32"
        assert_select "td[data-col=registered] small [aria-hidden]", text: "+1"
        assert_select "td[data-col=registered] small .sr-only", text: "+1 waiting"
        assert_select "td[data-col=state] .odt-state[data-tone=open]", text: "Registration open"
        assert_select ".odt-state i, [data-col=next]", count: 0
        assert_select "details[data-dashboard-row-menu] .seat-menu-panel" do
          assert_select "a:first-child[data-next-step][href=?]", organizer_tournament_path(event),
                        text: "Close registration"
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

    test "an event in play leads to its rounds, a league to its page" do
      live = tournament(:swiss, start: 1.hour.ago)
      league = LeagueBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
      sign_in users(:organizer_user)

      get organizer_root_path

      assert_select "tr[data-event=?] a[data-next-step][href=?]", live.id, organizer_tournament_rounds_path(live),
                    text: "Go to rounds"
      assert_select "tr[data-event=?] a[data-next-step][href=?]", league.id, organizer_league_path(league),
                    text: "Go to the league"
    end

    test "the next five events show and See all, with how many there are, opens the rest" do
      Event.staffed_by(users(:organizer_user)).destroy_all
      events = (1..7).map { |day| tournament(:registration_open, start: day.days.from_now) }
      sign_in users(:organizer_user)

      get organizer_root_path

      assert_equal events.map(&:id), rows.pluck("data-event")
      assert_equal events.last(2).map(&:id), rows.select { |row| row["data-over"] }.pluck("data-event")
      assert_select "[data-dashboard-part=upcoming] button[data-dashboard-all][aria-expanded=false]", 1 do
        assert_select "[data-all-label]", text: "See all"
        assert_select "small", text: "7"
      end

      events.last(2).each(&:destroy)
      get organizer_root_path

      assert_select "button[data-dashboard-all]", count: 0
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
        assert_select "details[data-dashboard-columns] input[type=checkbox][data-column]", 4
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
      assert_select "[data-sidebar-organizer]", count: 0
      assert_select "[data-dashboard-create]", count: 0
      assert_select "[data-dashboard-head] [data-dashboard-views]"
    end
  end
end
