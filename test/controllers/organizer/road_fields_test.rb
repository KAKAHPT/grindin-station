# frozen_string_literal: true

require "test_helper"

module Organizer
  # Road to Euro (2026-12-16): the tournament form's section where an organizer marks a cEDH tournament as a
  # qualifier with its number of tickets. A tournament that is not a qualifier keeps its form exactly as before.
  class RoadFieldsTest < ActionDispatch::IntegrationTest
    SECTIONS = %w[event structure results registration standings].freeze

    setup do
      @tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                            state: :registration_open)
      post session_path,
           params: { session: { email_address: users(:organizer_user).email_address, password: "password123" } }
    end

    teardown { Features.settings = nil }

    test "a new tournament saves its tickets" do
      post organizer_tournaments_path, params: {
        tournament: { name: "Qualifier", start_time: 1.day.from_now, end_time: 2.days.from_now,
                      game_format: "commander", road_ticket_count: "4" }
      }
      assert_equal 4, Tournament.find_by!(name: "Qualifier").road_ticket_count
    end

    test "the Settings save the tickets and a blank count stops being a qualifier" do
      patch organizer_tournament_path(@tournament), params: { tournament: { road_ticket_count: "3" } }
      assert_equal 3, @tournament.reload.road_ticket_count

      patch organizer_tournament_path(@tournament), params: { tournament: { road_ticket_count: "" } }
      assert_nil @tournament.reload.road_ticket_count
    end

    test "a 1v1 tournament is refused tickets" do
      assert_no_difference("Tournament.count") do
        post organizer_tournaments_path, params: {
          tournament: { name: "Duels", start_time: 1.day.from_now, end_time: 2.days.from_now,
                        game_format: "pauper", match_games: "1", road_ticket_count: "2" }
        }
      end
      assert_response :unprocessable_entity
      refusal = I18n.t("activerecord.errors.models.event.attributes.road_ticket_count.not_multiplayer")
      assert_select "[role=alert]", text: /#{refusal}/
    end

    test "with the module off the form has no section and a sent count is ignored" do
      Features.settings = Features.launch
      get edit_organizer_tournament_path(@tournament)
      assert_select "[data-road-fields]", false

      patch organizer_tournament_path(@tournament), params: { tournament: { road_ticket_count: "3" } }
      assert_nil @tournament.reload.road_ticket_count
    end

    test "the section: a checkbox and the tickets, unticked and hidden for a tournament that gives none" do
      get edit_organizer_tournament_path(@tournament)
      assert_select "section[data-road-fields]" do
        assert_select "input[type=checkbox][data-road-gives]:not([name]):not([checked])"
        assert_select "[data-road-count][hidden] input[name='tournament[road_ticket_count]'][min='1'][max='999']"
      end

      @tournament.update!(road_ticket_count: 5)
      get edit_organizer_tournament_path(@tournament)
      assert_select "input[data-road-gives][checked]"
      assert_select "[data-road-count]:not([hidden]) input[name='tournament[road_ticket_count]'][value='5']"
    end

    test "a tournament taken off the Road shows a note instead of the fields" do
      @tournament.update!(road_ticket_count: 2)
      @tournament.update_column(:road_excluded, true) # rubocop:disable Rails/SkipsModelValidations
      get edit_organizer_tournament_path(@tournament)
      assert_select "[data-road-excluded-note]"
      assert_select "input[name='tournament[road_ticket_count]']", false

      patch organizer_tournament_path(@tournament), params: { tournament: { road_ticket_count: "9" } }
      assert_equal 2, @tournament.reload.road_ticket_count
    end

    test "a 1v1 tournament's Settings have no section" do
      duel = TournamentBuilder.build(players: 2, organizer: event_organizers(:standard_organizer),
                                     state: :registration_open, format: "one_v_one")
      get edit_organizer_tournament_path(duel)
      assert_select "[data-road-fields]", false
    end

    test "the form's sections stay in their order, the Road's before Registration (the approved mockup)" do
      get edit_organizer_tournament_path(@tournament)
      headings = css_select("[data-settings] form h2.form-section").map { |h| h.text.squish }
      expected = SECTIONS.map { |key| I18n.t("organizer.settings.#{key}") }
      assert_equal expected, headings - [I18n.t("road.form.title"), I18n.t("judge_applications.title")]
      assert_equal I18n.t("road.form.title"), headings[SECTIONS.index("registration")]
    end
  end
end
