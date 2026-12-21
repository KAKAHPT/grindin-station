# frozen_string_literal: true

require "test_helper"

module Organizer
  # Owner on a phone, 2026-12-21: the league's Players tab was a list of names with Remove, and a long name pushed
  # Remove onto the next line. Now each row is the name on one line with place · points · W-L-D · games under it and
  # a ⋯ at the right; the chips All · Unpaid · Suspended · Removed narrow the list; a row opens the player's sheet
  # (figures, games, suspend 1/3/7 days or until a date with a reason, Mark paid, Remove).
  class LeaguePlayerSheetTest < ActionDispatch::IntegrationTest
    setup do
      @organizer = event_organizers(:standard_organizer)
      @league = LeagueBuilder.build(players: 5, organizer: @organizer)
      @players = @league.event_participants.order(:created_at).to_a
      @player = @players.first
    end

    def sign_in(user)
      post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
    end

    def staff(role)
      user = User.create!(name: "Staff #{role}", email_address: "#{role}-#{SecureRandom.hex(3)}@example.com",
                          password: "password123")
      @league.event_staff.create!(user: user, role: role)
      user
    end

    test "each row: the name on one line, its figures, a ⋯ that opens the sheet" do
      pod = LeagueBuilder.fill_table!(@league, @players.first(4))
      Results::Apply.call(pod: pod, type: "Win", winner: @player, by: @organizer.user)
      sign_in @organizer.user
      get organizer_league_path(@league, tab: "players")

      sheet = organizer_league_player_path(@league, @player)
      assert_select "[data-roster-player='#{@player.id}']" do
        assert_select "[data-roster-name].truncate", text: @player.name
        assert_select "[data-roster-line]", text: /#1/
        assert_select "a[data-roster-more][href='#{sheet}'][data-turbo-frame='modal']"
      end
      assert_select "[data-roster-player] form", 0
    end

    test "the chips narrow the list: unpaid, suspended, removed" do
      @league.update_columns(price: 10) # rubocop:disable Rails/SkipsModelValidations
      @players[1].update!(paid: true)
      @players[2].update!(suspended_until: 2.days.from_now, suspension_reason: "x")
      @players[3].update!(dropped: true)
      sign_in @organizer.user

      get organizer_league_path(@league, tab: "players")
      assert_select "[data-roster-chip]", 4
      assert_select "[data-roster-player]", 5

      get organizer_league_path(@league, tab: "players", show: "suspended")
      assert_select "[data-roster-player]", 1
      assert_select "[data-roster-player='#{@players[2].id}'] [data-roster-line]", text: /Suspended until/

      get organizer_league_path(@league, tab: "players", show: "removed")
      assert_select "[data-roster-player]", 1

      get organizer_league_path(@league, tab: "players", show: "unpaid")
      assert_select "[data-roster-player]", 3
    end

    test "the sheet: figures, games, suspend, mark paid and remove" do
      @league.update_columns(price: 10) # rubocop:disable Rails/SkipsModelValidations
      sign_in @organizer.user
      get organizer_league_player_path(@league, @player)

      assert_response :success
      assert_select "[data-player-sheet] [data-sheet-figure]", 4
      assert_select "form[action='#{organizer_league_player_suspension_path(@league,
                                                                            @player)}'][data-turbo-frame='_top']" do
        assert_select "input[type=radio][name=days]", 4
        assert_select "input[type=date][name=until]"
        assert_select "textarea[name=reason][required][maxlength='300']"
      end
      assert_select "form[action='#{paid_participant_organizer_league_path(@league, participant_id: @player.id)}']"
      assert_select "form[action='#{drop_participant_organizer_league_path(@league, participant_id: @player.id)}']"
    end
  end
end
