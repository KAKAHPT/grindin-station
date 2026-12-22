# frozen_string_literal: true

require "test_helper"

module Organizer
  class RosterUndoAndSearchTest < ActionDispatch::IntegrationTest
    setup do
      post session_path,
           params: { session: { email_address: users(:organizer_user).email_address, password: "password123" } }
      @event = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                       state: :registration_open)
    end

    test "Undo Drop on someone taken off the waiting list puts them back in it" do
      @event.update!(maximum_participants: 4, waitlist_enabled: true)
      first, second = %i[player_one player_two].map { |key| Registrations::Enroll.call(event: @event, player: players(key)) }
      patch drop_organizer_tournament_event_participant_path(@event, first)
      assert first.reload.dropped?

      patch organizer_tournament_event_participant_path(@event, first),
            params: { event_participant: { dropped: false } }

      assert first.reload.waitlisted?
      assert_equal [1, 2], [first.waitlist_position, second.reload.waitlist_position]
      assert_equal I18n.t("flash.notice.drop_undone_waitlist", name: first.name, position: 1), flash[:notice]
    end

    test "Readmit in a league puts a player taken off the waiting list back on it" do
      league = LeagueBuilder.build(players: 2, organizer: event_organizers(:standard_organizer), state: :play)
      league.update_columns(waitlist_enabled: true, participants_range: 0..2) # rubocop:disable Rails/SkipsModelValidations
      waiting = Registrations::Enroll.call(event: league.reload, player: players(:player_one))
      Registrations::Drop.call(participant: waiting, by: users(:organizer_user))

      patch readmit_participant_organizer_league_path(league, waiting)

      assert waiting.reload.waitlisted?
      assert_equal I18n.t("flash.notice.drop_undone_waitlist", name: waiting.name, position: 1), flash[:notice]
    end

    test "a name in another alphabet finds only that player" do
      ["Иван Петров", "Павел Сидоров"].each do |name|
        @event.event_participants.create!(player_name: name, accepted_terms: true)
      end

      get organizer_tournament_event_participants_path(@event, layout: "application", query: "иван")

      assert_select "[data-desk-row], tbody tr", text: /Иван/
      assert_select "[data-desk-row], tbody tr", text: /Павел/, count: 0
    end

    test "with Discord names the desk finds a player by the real name, accents ignored" do
      user = users(:player_one)
      user.update!(name: "Rúben Silva")
      Identity.create!(user: user, provider: "discord", uid: "77", name: "kakah")
      @event.update!(player_names: "discord")
      Registrations::Enroll.call(event: @event, player: user.player)

      %w[ruben kakah].each do |query|
        get organizer_tournament_event_participants_path(@event, layout: "application", query: query)
        assert_response :success
        assert_match "kakah", response.body, query
      end
      assert_select "[data-message-option][data-name='kakah'][data-search*='Rúben Silva']"
    end
  end
end
