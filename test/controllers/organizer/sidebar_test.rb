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

    test "the menu offers a + for each kind the organizer can create" do
      get organizer_root_path

      assert_select "[data-sidebar-new=tournaments][href=?]", new_organizer_tournament_path
      assert_select "[data-sidebar-new=leagues][href=?]", new_organizer_league_path
      assert_select "[data-sidebar-new=circuits][href=?]", new_organizer_circuit_path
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
  end
end
