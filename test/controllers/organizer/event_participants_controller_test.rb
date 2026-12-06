# frozen_string_literal: true

require "test_helper"

module Organizer
  class EventParticipantsControllerTest < ActionDispatch::IntegrationTest
    include RateLimitStore

    setup do
      @tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                            state: :registration_open)
      post session_path, params: { session: { email_address: users(:organizer_user).email_address,
                                              password: "password123" } }
    end

    test "the by e-mail tab without an e-mail adds nobody (it was saved as a guest called Manual player N)" do
      assert_no_difference -> { @tournament.event_participants.count } do
        post organizer_tournament_event_participants_path(@tournament),
             params: { mode: "email", event_participant: { player_email: "", player_name: "", accepted_terms: "1" } }
      end

      assert_response :unprocessable_entity
      assert_select "[data-errors]", text: /e-mail/
    end

    test "the rules box of the Add player dialog is required and Log out posts to /session" do
      get new_organizer_tournament_event_participant_path(@tournament)

      assert_select "input[type=checkbox][name='event_participant[accepted_terms]'][required]"
      assert_select "a.topbar-me-out[href=?]", session_path
    end

    test "adding an e-mail already in the event re-renders with the error" do
      email = @tournament.event_participants.first.player.user.email_address

      assert_no_difference -> { @tournament.event_participants.count } do
        post organizer_tournament_event_participants_path(@tournament),
             params: { event_participant: { player_email: email, player_name: "Dup", accepted_terms: "1" } }
      end

      assert_response :unprocessable_entity
      assert_match "is already in this event", response.body
    end

    test "a refused form comes back as a whole styled page, and as the dialog to the dialog's frame" do
      params = { mode: "manual", event_participant: { player_name: "No rules" } }

      post organizer_tournament_event_participants_path(@tournament), params: params
      assert_response :unprocessable_entity
      assert_select "html head link[rel=stylesheet]"
      assert_select "turbo-frame#modal form", count: 0

      post organizer_tournament_event_participants_path(@tournament),
           params: params, headers: { "Turbo-Frame" => "modal" }
      assert_response :unprocessable_entity
      assert_select "turbo-frame#modal form"
    end

    test "a guest added with no name and no e-mail is called Manual player 1" do
      post organizer_tournament_event_participants_path(@tournament),
           params: { event_participant: { accepted_terms: "1" } }

      assert_response :redirect
      assert_equal "Manual player 1", @tournament.event_participants.order(:created_at).last.name
    end

    test "the search masks e-mails in name mode, hides private profiles and matches a full e-mail only" do
      inside = @tournament.event_participants.first.player.user
      outsider = User.create!(name: "Zed Outsider", email_address: "zed@example.org", password: "password123")
      hidden = User.create!(name: "Zed Hidden", email_address: "hidden@example.org", password: "password123",
                            visibility: "private")

      get search_organizer_tournament_event_participants_path(@tournament, mode: "name", q: inside.name.first(6)),
          as: :json
      assert_response :success
      row = response.parsed_body.find { |r| r["player_id"] == inside.player.id }
      assert row["in_event"]
      assert_match(/\A.…@/, row["email"])

      get search_organizer_tournament_event_participants_path(@tournament, mode: "name", q: "Zed"), as: :json
      assert_equal [outsider.player.id], response.parsed_body.pluck("player_id"), "private profiles stay out"
      assert_not_includes response.body, hidden.email_address

      get search_organizer_tournament_event_participants_path(@tournament, mode: "email", q: "zed@"), as: :json
      assert_empty response.parsed_body, "no substring match on e-mails"
      get search_organizer_tournament_event_participants_path(@tournament, mode: "email", q: "@example"), as: :json
      assert_empty response.parsed_body

      get search_organizer_tournament_event_participants_path(@tournament, mode: "email", q: "Zed@Example.org"),
          as: :json
      assert_equal([[outsider.player.id, "zed@example.org", false]],
                   response.parsed_body.map { |r| r.values_at("player_id", "email", "in_event") })
    end

    test "a player picked by name is added by player_id; the name tab without a pick re-renders with the error" do
      outsider = User.create!(name: "Zed Outsider", email_address: "zed@example.org", password: "password123")

      assert_difference -> { @tournament.event_participants.count }, 1 do
        post organizer_tournament_event_participants_path(@tournament),
             params: { mode: "name", event_participant: { player_id: outsider.player.id, accepted_terms: "1" } }
      end
      assert_equal outsider.player.id, @tournament.event_participants.order(:created_at).last.player_id

      assert_no_difference -> { @tournament.event_participants.count } do
        post organizer_tournament_event_participants_path(@tournament),
             params: { mode: "name", event_participant: { accepted_terms: "1" } }
      end
      assert_response :unprocessable_entity
      assert_match "Pick a player from the list", response.body
      assert_select "[data-add-tabs] [aria-selected=true]", text: "By name"
    end

    test "the search allows sixty lookups a minute per organizer" do
      with_memory_rate_limit_store do
        60.times do
          get search_organizer_tournament_event_participants_path(@tournament, mode: "name", q: "load"), as: :json
          assert_response :success
        end
        get search_organizer_tournament_event_participants_path(@tournament, mode: "name", q: "load"), as: :json
        assert_response :too_many_requests
      end
    end

    test "a second guest with the same name re-renders with the error" do
      2.times do
        post organizer_tournament_event_participants_path(@tournament),
             params: { event_participant: { player_name: "Ana Costa", accepted_terms: "1" } }
      end

      assert_response :unprocessable_entity
      assert_match "name already used in this event", response.body
    end
  end
end
