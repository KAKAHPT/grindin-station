# frozen_string_literal: true

require "test_helper"

module Organizer
  # Adding staff by the name picked from the list, on a tournament and on a league.
  class StaffByNameTest < ActionDispatch::IntegrationTest
    setup do
      organizer = event_organizers(:standard_organizer)
      post session_path, params: { session: { email_address: organizer.user.email_address, password: "password123" } }
      @person = users(:player_one)
      tournament = TournamentBuilder.build(players: 4, organizer: organizer, state: :registration_open)
      league = LeagueBuilder.build(players: 5, organizer: organizer)
      @places = [
        [tournament, organizer_tournament_staff_index_path(tournament),
         organizer_tournament_staff_index_path(tournament)],
        [league, staff_organizer_league_path(league), organizer_league_path(league, tab: "staff")]
      ]
    end

    def add(path, **) = post(path, params: { event_staff: { role: "scorekeeper", ** } })

    test "the person picked joins, and their e-mail stays hidden" do
      @places.each do |event, path, page|
        add(path, person: "play", person_id: @person.id)
        assert_equal([@person, "scorekeeper"], event.event_staff.sole.then { |row| [row.user, row.role] })

        get page
        assert_select "td", text: /Player One/
        assert_no_match @person.email_address, response.body
        assert_match "@#{@person.handle}", response.body
      end
    end

    test "with the whole e-mail typed it shows, private profile or not" do
      @person.update!(visibility: "private")
      @places.each do |event, path, page|
        add(path, person: " #{@person.email_address.upcase} ")
        assert_equal @person, event.event_staff.sole.user

        get page
        assert_match @person.email_address, response.body
      end
    end

    test "the @handle finds a profile that is not private" do
      @places.each do |event, path,|
        add(path, person: "@#{@person.handle}") or assert_equal(@person, event.event_staff.sole.user)
      end
      EventStaff.delete_all
      @person.update!(visibility: "private")
      @places.each do |event, path,|
        add(path, person: "@#{@person.handle}")
        add(path, person: "", person_id: @person.id)
        assert_equal 0, event.event_staff.count
      end
    end

    test "a name that was not picked adds nobody and says what to do" do
      @places.each do |event, path, page|
        add(path, person: @person.name)
        assert_redirected_to page
        assert_equal I18n.t("flash.alert.staff_user_not_found"), flash[:alert]
        assert_equal 0, event.event_staff.count
      end
    end

    test "the field asks for a name and offers the event's own list" do
      @places.each do |event, _, page|
        get page
        assert_select "[data-people-picker-url-value=?]", people_path(for: "staff", id: event.id) do
          assert_select "input[role=combobox][name='event_staff[person]'][autocomplete=off]"
          assert_select "input[type=hidden][name='event_staff[person_id]']"
        end
      end
    end
  end
end
