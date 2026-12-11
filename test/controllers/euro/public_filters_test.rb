# frozen_string_literal: true

require "test_helper"

module Euro
  # Owner, 2026-12-11: the public page filters by country and by TO: events (to come and played), qualified players,
  # commanders and organizers. The figures on top never change with a filter.
  class PublicFiltersTest < ActionDispatch::IntegrationTest
    include EuroTickets

    setup do
      euro_final_to(users(:player_one))
      @spain = euro_country_to(users(:player_two), country: "ES")
      @catalunya = euro_regional_to(users(:player_three), parent: @spain)
      @portugal = euro_country_to(users(:player_four), country: "PT")
      euro_seats(100)
      euro_pool("ES", 30)
      euro_pool("PT", 10)
      @catalunya.update!(tickets: 10)
      @madrid = euro_accepted(@spain, tickets: 4)
      @barcelona = euro_accepted(@catalunya, tickets: 3)
      @porto = euro_accepted(@portugal, tickets: 2)
      @sevilla = euro_finished(@spain, tickets: 2)
      @lisboa = euro_finished(@portugal, tickets: 2)
      @winner = euro_qualified(@sevilla, :player_two)
      @other = euro_qualified(@lisboa, :player_four)
    end

    def shown = css_select("[data-euro-next] [data-euro-event]").pluck("data-euro-event")

    test "the events card offers a country and a TO filter, and To come · Played" do
      get euro_path

      assert_select "[data-euro-next] form[data-euro-filters]" do
        assert_select "select[name=country] option", text: /Spain \(3\)/
        assert_select "select[name=country] option", text: /Portugal \(2\)/
        assert_select "select[name=to] option", count: 4
        assert_select "select[name=to] option[value='#{@catalunya.id}']", text: /#{users(:player_three).name}/
      end
      assert_select "[data-euro-when] a", count: 2
      assert_equal [@madrid, @barcelona, @porto].map(&:id).sort, shown.sort
    end

    test "a country narrows the events to come, a TO narrows them to that TO's own" do
      get euro_path(country: "ES")
      assert_equal [@madrid.id, @barcelona.id].sort, shown.sort
      assert_select "select[name=country] option[selected][value=ES]"

      get euro_path(to: @catalunya.id)
      assert_equal [@barcelona.id], shown
      assert_select "select[name=to] option[selected][value='#{@catalunya.id}']"

      get euro_path(country: "PT", to: @catalunya.id)
      assert_empty shown
      assert_select "[data-euro-no-events]"
    end

    test "Played lists the finished events, with the same filters" do
      get euro_path(show: "played")
      assert_equal [@sevilla.id, @lisboa.id].sort, shown.sort
      assert_select "form[data-euro-filters] input[type=hidden][name=show][value=played]"

      get euro_path(show: "played", country: "PT")
      assert_equal [@lisboa.id], shown
    end

    test "more than six events show six and a link to all; a filter shows every match" do
      5.times { euro_accepted(@spain, tickets: 1) }

      get euro_path
      assert_equal 6, shown.size
      assert_select "a[data-euro-all-events]", text: /8/

      get euro_path(all: "1")
      assert_equal 8, shown.size

      get euro_path(country: "ES")
      assert_equal 7, shown.size
    end

    test "the qualified players and the commanders follow the TO filter" do
      get euro_path(tab: "qualified", to: @portugal.id)
      assert_select "tr[data-euro-qualified]", count: 1
      assert_select "tr[data-euro-qualified='#{@other.id}']"
      assert_select "form[data-euro-filters] select[name=to] option[selected][value='#{@portugal.id}']"

      get euro_path(tab: "metagame", to: @spain.id)
      assert_response :success
      assert_select "form[data-euro-filters] select[name=to]"
    end

    test "the organizers follow the country and the TO" do
      get euro_path(tab: "organizers")
      assert_select "[data-euro-organizer]", count: 3
      assert_select "form[data-euro-filters] select[name=country]"

      get euro_path(tab: "organizers", country: "ES")
      assert_select "[data-euro-organizer]", count: 2

      get euro_path(tab: "organizers", to: @portugal.id)
      assert_select "[data-euro-organizer]", count: 1
      assert_select "[data-euro-organizer='#{@portugal.id}']"
      assert_select "[data-euro-tabs] a", text: /Organizers\s*3/
    end

    test "an unknown TO or one without events in the circuit is ignored, and the figures never change" do
      get euro_path
      figures = css_select("[data-euro-figures]").text.squish

      get euro_path(to: "not-a-role", country: "ES")
      assert_response :success
      assert_equal [@madrid.id, @barcelona.id].sort, shown.sort
      assert_equal figures, css_select("[data-euro-figures]").text.squish

      get euro_path(to: Role.find_by!(role: "final_to").id)
      assert_equal 3, shown.size
    end
  end
end
