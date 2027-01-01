# frozen_string_literal: true

require "test_helper"

module Organizer
  # Option B's left menu frames the dashboard, the lists, the circuit pages and the organizer profile editor; the
  # tournament and league organizer pages keep their own tabs, and the circuit forms open as a modal card.
  class SidebarTest < ActionDispatch::IntegrationTest
    setup do
      @organizer = users(:organizer_user)
      post session_path, params: { session: { email_address: @organizer.email_address, password: "password123" } }
    end

    teardown { Features.settings = nil }

    test "each framed page shows the menu with its own line marked" do
      circuit = circuits(:standard_circuit)
      {
        organizer_root_path => "dashboard",
        organizer_tournaments_path => "tournaments",
        organizer_leagues_path => "leagues",
        organizer_circuits_path => "circuits",
        organizer_circuit_path(circuit) => "circuits",
        edit_organizer_about_path => "profile"
      }.each do |path, line|
        get path
        assert_response :success, path
        assert_select "[data-organizer-sidebar] [data-sidebar-line=#{line}][aria-current=page]", 1, path
      end
    end

    test "the organizer's logo and name stand on top of the menu and open the profile editor" do
      get organizer_root_path

      assert_select "[data-organizer-sidebar] a[data-sidebar-organizer][href=?]", edit_organizer_about_path do
        assert_select "img, .odt-logo-initials", 1
        assert_select "span", text: @organizer.event_organizer.name
      end
    end

    test "the menu in order: the dashboard first, the profile and the community, the events, then the rest" do
      get organizer_root_path

      assert_equal %w[dashboard profile community tournaments leagues circuits], menu_lines.first(6)
      assert_equal %w[collaborations api settings subscription], menu_lines.drop(6)
    end

    test "the Stream Kit page is under My Subscription in the menu" do
      get organizer_stream_kit_path

      assert_select "[data-organizer-sidebar] [aria-current=page]", 1
      assert_select "[data-sidebar-line=subscription][aria-current=page]", 1
    end

    test "nothing is created from the menu: each list has Create" do
      [organizer_tournaments_path, organizer_leagues_path, organizer_circuits_path].each do |path|
        get path

        assert_select "[data-organizer-sidebar] a[href$='/new']", 0, path
        assert_select "details[data-create-menu] a[data-create-kind]", 3, path
      end
    end

    test "staff who organize nothing keep the guide in the menu, with the dashboard, their events and Settings" do
      judge = users(:player_one)
      event = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
      EventStaff.create!(event: event, user: judge, role: "judge")
      judge.update!(password: "password123")
      post session_path, params: { session: { email_address: judge.email_address, password: "password123" } }

      get organizer_root_path

      assert_equal %w[dashboard tournaments leagues guide settings], menu_lines
      assert_select "a[data-sidebar-line=guide][download]", text: "Organizer guide", count: 1
    end

    test "on phones the menu is a drawer: a tab on the left edge opens it, a close button and the backdrop close it" do
      get organizer_root_path

      assert_select "input#organizer-menu-toggle[type=checkbox][data-organizer-menu-toggle]"
      assert_select "label[for=organizer-menu-toggle][data-organizer-menu-tab]"
      assert_select "label[for=organizer-menu-toggle][data-organizer-menu-backdrop]"
      assert_select "[data-organizer-sidebar] label[for=organizer-menu-toggle][data-organizer-menu-close]"
    end

    test "the circuit forms open as a centred card, without the menu squeezing them" do
      circuit = circuits(:standard_circuit)
      [new_organizer_circuit_path, edit_organizer_circuit_path(circuit)].each do |path|
        get path
        assert_response :success, path
        assert_select "[data-organizer-sidebar]", 0, path
        assert_select "div.col-span-full.max-w-xl form", 1, path
      end
    end

    test "a paused module has no line" do
      Features.settings = Features::NAMES.index_with(true).merge(leagues: false)

      get organizer_root_path

      assert_select "[data-sidebar-line=leagues]", count: 0
      assert_select "[data-sidebar-line=tournaments]"
    end

    test "a tournament's organizer page keeps its own tabs, without the menu" do
      get organizer_tournament_path(events(:small_tournament))

      assert_response :success
      assert_select "[data-organizer-sidebar]", count: 0
    end

    private

    def menu_lines = css_select("[data-organizer-sidebar] [data-sidebar-line]").pluck("data-sidebar-line")
  end
end
