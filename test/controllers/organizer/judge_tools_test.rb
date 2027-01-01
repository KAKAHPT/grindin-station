# frozen_string_literal: true

require "test_helper"

module Organizer
  # Judge Center tools (2026-12-12): notes, deck checks, the player and table sheets, messages to the staff.
  class JudgeToolsTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
    setup do
      @tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
      @round = @tournament.rounds.create!(type: SwissRound, number: 1)
      @round.update_columns(published: true, started_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
      @pod = @round.pods.order(:number).first
      @participant = @pod.event_participants.first
      @users = { "organizer" => users(:organizer_user) }
      %w[judge scorekeeper].each do |role|
        user = User.create!(name: role.capitalize, email_address: "#{role}-#{SecureRandom.hex(3)}@example.com",
                            password: "password123")
        EventStaff.create!(event: @tournament, user: user, role: role)
        @users[role] = user
      end
      @other = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
    end

    test "a judge writes a note about a player from the sheet and sees it there" do
      sign_in_as("judge")
      post organizer_tournament_judge_notes_path(@tournament),
           params: { note: { body: "Asked about the stack twice.", event_participant_id: @participant.id,
                             pod_id: @pod.id } }

      note = @tournament.judge_notes.sole
      assert_redirected_to organizer_tournament_judge_sheet_path(@tournament, @participant, pod_id: @pod.id)
      assert_equal [@users["judge"], 1, @pod.number], [note.user, note.round_number, note.table_number]

      get organizer_tournament_judge_sheet_path(@tournament, @participant, pod_id: @pod.id)
      assert_response :success
      assert_select "[data-judge-note]", text: /Asked about the stack twice\./
      assert_select "[data-judge-note]", text: /Judge/
    end

    test "a table note goes back to the table sheet" do
      sign_in_as("organizer")
      post organizer_tournament_judge_notes_path(@tournament), params: { note: { body: "Noisy", pod_id: @pod.id } }

      assert_redirected_to organizer_tournament_table_sheet_path(@tournament, @pod)
      get organizer_tournament_table_sheet_path(@tournament, @pod)
      assert_select "[data-judge-note]", text: /Noisy/
    end

    test "an empty note is drawn again with the error and saves nothing" do
      sign_in_as("judge")
      post organizer_tournament_judge_notes_path(@tournament),
           params: { note: { body: "  ", event_participant_id: @participant.id, pod_id: @pod.id } }

      assert_response :unprocessable_content
      assert_select "[role=alert]"
      assert_equal 0, JudgeNote.count
    end

    test "a player or a table of another event is not found and nothing is saved" do
      sign_in_as("judge")
      post organizer_tournament_judge_notes_path(@tournament),
           params: { note: { body: "x", event_participant_id: @other.event_participants.first.id } }
      assert_response :not_found

      other_pod = @other.rounds.create!(type: SwissRound, number: 1).pods.first
      post organizer_tournament_judge_notes_path(@tournament), params: { note: { body: "x", pod_id: other_pod.id } }
      assert_response :not_found

      get organizer_tournament_judge_sheet_path(@tournament, @other.event_participants.first)
      assert_response :not_found
      assert_equal 0, JudgeNote.count
    end

    test "a scorekeeper and a player cannot read or write notes" do
      JudgeNote.create!(event: @tournament, user: @users["judge"], event_participant: @participant, body: "Secret")
      sign_in_as("scorekeeper")
      get organizer_tournament_judge_sheet_path(@tournament, @participant)
      assert_response :redirect
      post organizer_tournament_judge_notes_path(@tournament),
           params: { note: { body: "x", event_participant_id: @participant.id } }
      assert_response :redirect
      assert_equal 1, JudgeNote.count

      delete session_path
      player = @participant.player.user
      player.update!(password: "password123")
      post session_path, params: { session: { email_address: player.email_address, password: "password123" } }
      get organizer_tournament_judge_sheet_path(@tournament, @participant)
      assert_not_includes response.body, "Secret"
    end

    test "the sheet shows the player's deck checks and penalties in their tabs" do
      DeckCheck.create!(event: @tournament, user: @users["judge"], event_participant: @participant, outcome: "problem",
                        body: "Missing Island")
      Infraction.create!(event: @tournament, player: @participant.player, pod: @pod, kind: "tournament_errors",
                         category: "deck_problem", penalty: "warning", given_by: @users["judge"],
                         description: "Sideboard card in the deck")
      sign_in_as("judge")

      get organizer_tournament_judge_sheet_path(@tournament, @participant, tab: "checks")
      assert_select "[data-deck-check=problem]", text: /Missing Island/

      get organizer_tournament_judge_sheet_path(@tournament, @participant, tab: "penalties")
      assert_select "[data-sheet-penalty]", count: 1
    end

    test "a deck check opens with the registered list and a clock; all good goes back to the sheet" do
      sign_in_as("judge")
      get new_organizer_tournament_deck_check_path(@tournament, participant_id: @participant.id, pod_id: @pod.id)
      assert_response :success
      assert_select "[data-deck-check-clock]"
      assert_select "form[data-deck-check-form] input[name='deck_check[outcome]']", count: 2

      post organizer_tournament_deck_checks_path(@tournament),
           params: { deck_check: { event_participant_id: @participant.id, pod_id: @pod.id, outcome: "ok",
                                   started_at: 3.minutes.ago.iso8601 } }

      check = DeckCheck.sole
      assert check.ok?
      assert_not_nil check.started_at
      assert_redirected_to organizer_tournament_judge_sheet_path(@tournament, @participant, pod_id: @pod.id,
                                                                                            tab: "checks")
    end

    test "a deck check shows the frozen list with a search, else the link, else the typed names" do
      sign_in_as("judge")
      open_check = -> { get new_organizer_tournament_deck_check_path(@tournament, participant_id: @participant.id) }

      @participant.update_columns(deck_snapshot: decks(:four_c_p).data, deck_snapshot_at: 1.day.ago) # rubocop:disable Rails/SkipsModelValidations
      open_check.call
      assert_select "[data-deck-check-list] li", minimum: 1
      assert_select "input[data-deck-check-search]"

      @participant.update_columns(deck_snapshot: nil, decklist: "https://moxfield.com/decks/abc123") # rubocop:disable Rails/SkipsModelValidations
      open_check.call
      assert_select "[data-deck-check-link] a[href='https://moxfield.com/decks/abc123'][target=_blank]"

      @participant.update_columns(decklist: "Kinnan, Bonder Prodigy") # rubocop:disable Rails/SkipsModelValidations
      open_check.call
      assert_select "[data-deck-check-nothing]", text: /Kinnan, Bonder Prodigy/
      assert_select "form[data-deck-check-form]"
    end

    test "every card of the deck check has a box to tick, the commanders too, in a tournament and in a league" do
      sign_in_as("judge")
      league = LeagueBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
      EventStaff.create!(event: league, user: @users["judge"], role: "judge")
      deck = decks(:four_c_p).data.deep_dup
      deck["cards"] << { "name" => "Island", "quantity" => 12, "group" => "Land" }

      [@participant, league.event_participants.first].each do |entry|
        entry.update_columns(deck_snapshot: deck, deck_snapshot_at: 1.day.ago) # rubocop:disable Rails/SkipsModelValidations
        get polymorphic_path([:new, :organizer, entry.event, :deck_check], participant_id: entry.id)

        assert_select "[data-deck-check-list] li input[type=checkbox]", count: 6
        assert_select "[data-deck-group]:first-of-type", text: /Commanders \(2\)\s+1\s+Kraum, Ludevic's Opus/
        assert_select "[data-deck-group]", text: /Lands \(13\)/
        assert_select ".deck-ticks-bar p", text: "0 of 17 ticked"
        assert_select ".deck-ticks-bar input.switch[role=switch]", count: 1
      end
    end

    test "a problem found opens the penalty form filled in" do
      sign_in_as("judge")
      post organizer_tournament_deck_checks_path(@tournament),
           params: { deck_check: { event_participant_id: @participant.id, pod_id: @pod.id, outcome: "problem",
                                   body: "99 cards" } }

      assert_redirected_to new_organizer_tournament_round_pod_infraction_path(
        @tournament, @round, @pod, player_id: @participant.player_id, back: "judge", kind: "tournament_errors",
                                   category: "deck_problem", deck_check: DeckCheck.sole.id
      )
      assert_not_includes response.location, "99+cards", "the text stays out of the address"
      follow_redirect!
      assert_select "select[name='infraction[category]'] option[selected][value=deck_problem]"
      assert_select "textarea[name='infraction[description]']", text: /99 cards/
    end

    test "the penalty form reads the problem only from a deck check of its own event" do
      sign_in_as("judge")
      judge = User.find_by!(name: "Judge")
      theirs = @other.event_participants.first
      check = DeckChecks::Record.call(event: @other, judge: judge, participant: theirs, pod: nil, outcome: "problem",
                                      body: "Secret text of another event", started_at: nil)
      get new_organizer_tournament_round_pod_infraction_path(
        @tournament, @round, @pod,
        player_id: @participant.player_id, kind: "tournament_errors", category: "deck_problem", deck_check: check.id
      )
      assert_response :success
      assert_select "textarea[name='infraction[description]']", text: ""
    end

    test "a problem without a text is drawn again" do
      sign_in_as("judge")
      post organizer_tournament_deck_checks_path(@tournament),
           params: { deck_check: { event_participant_id: @participant.id, outcome: "problem", body: "" } }

      assert_response :unprocessable_content
      assert_equal 0, DeckCheck.count
    end

    test "the penalty form takes only real kinds and categories from the address" do
      sign_in_as("judge")
      get new_organizer_tournament_round_pod_infraction_path(@tournament, @round, @pod,
                                                             player_id: @participant.player_id, kind: "nonsense",
                                                             category: "deck_problem")
      assert_response :success
      assert_select "select[name='infraction[kind]'] option[selected][value=game_play_errors]"
      assert_select "select[name='infraction[category]'] option[selected][value=game_rule_violation]"
    end

    test "a message to the team reaches the other staff on the bell" do
      sign_in_as("judge")
      post organizer_tournament_staff_messages_path(@tournament),
           params: { message: { body: "I need help at table 2." } }, as: :turbo_stream

      assert_response :success
      assert_equal [@users["organizer"].id], Notification.where(kind: "staff_message").pluck(:user_id)
    end

    test "the Judge Center shows each seat's menu and the markers" do
      JudgeNote.create!(event: @tournament, user: @users["judge"], event_participant: @participant, body: "One")
      DeckCheck.create!(event: @tournament, user: @users["judge"], event_participant: @participant, outcome: "ok")
      sign_in_as("judge")
      get organizer_tournament_judge_calls_path(@tournament)

      assert_select "[data-seat-menu]", count: @round.pods.sum { |pod| pod.seatings.size }
      assert_select "[data-seat-notes]", text: /1/
      assert_select "[data-seat-check=ok]"
      assert_select "[data-judge-latest-notes] [data-judge-note]", text: /One/
      assert_select "[data-staff-message] form[action=?]", organizer_tournament_staff_messages_path(@tournament)
      assert_select "turbo-frame#modal[data-turbo-permanent]"
    end

    test "the league Judge Center has the same tools" do
      league = LeagueBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
      sign_in_as("organizer")
      post organizer_league_judge_notes_path(league),
           params: { note: { body: "League note", event_participant_id: league.event_participants.first.id } }

      assert_redirected_to organizer_league_judge_sheet_path(league, league.event_participants.first)
    end

    private

    def sign_in_as(role)
      user = @users.fetch(role)
      post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
    end
  end
end
