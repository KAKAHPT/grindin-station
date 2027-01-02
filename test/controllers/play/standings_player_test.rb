# frozen_string_literal: true

require "test_helper"

module Play
  # The standings' player dialog: a name opens that player's path through the event, while it runs and at the end.
  class StandingsPlayerTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
    setup do
      @tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
      @tournament.update_columns(swiss_rounds_count: 1, top_cut_size: 0) # rubocop:disable Rails/SkipsModelValidations
      @round = @tournament.rounds.create!(type: SwissRound, number: 1)
      @round.update!(published: true, started_at: 1.hour.ago)
      TournamentBuilder.play_round!(@tournament, winners: { 1 => 0, 2 => :draw })
      pod = @round.pods.find_by!(number: 1)
      @winner, @loser = pod.seatings.order(:order).first(2).map(&:event_participant)
    end

    # As in the leagues, a name opens the player's path while the event runs too: the closed
    # rounds, the round being played (Playing) and the player's place right now.
    test "while the event runs, a name opens the path with the round being played and the current place" do
      live = @tournament.rounds.create!(type: SwissRound, number: 2)
      live.update!(published: true, started_at: 10.minutes.ago)

      get play_standings_path(@tournament.slug)
      assert_select "dialog[data-player-path-dialog] turbo-frame#player_path"
      assert_select "a[data-player-path][data-turbo-frame=player_path][href=?]",
                    play_standing_player_path(@tournament.slug, @winner)

      get play_standing_player_path(@tournament.slug, @winner)
      assert_response :success
      assert_select "[data-path-round='1'] [data-path-result=win]"
      assert_select "[data-path-round='2'] [data-path-result=playing]", text: /Playing/
      rows = Feeds::Standings.ranked(@tournament, EventParticipant.standings_for(@tournament))
      place = rows.index { |row| row.id == @winner.id } + 1
      assert_select "[data-path-stats]", text: /##{place}/
    end

    test "opened in a tab of its own, the path is the standings page" do
      get play_standing_player_path(@tournament.slug, @winner), headers: { "Sec-Fetch-Dest" => "document" }
      assert_redirected_to play_standings_path(@tournament.slug)
    end

    test "before the first round, names keep their profile link and a path answers 404" do
      @tournament.update_columns(state: Tournament.states[:registration_open]) # rubocop:disable Rails/SkipsModelValidations

      get play_standings_path(@tournament.slug)
      assert_select "a[data-player-path]", 0
      get play_standing_player_path(@tournament.slug, @winner)
      assert_response :not_found
    end

    test "final standings open a player's path: table, seat, result and who sat with them" do
      @tournament.update!(state: :finished)

      get play_standings_path(@tournament.slug)
      assert_select "dialog[data-player-path-dialog] turbo-frame#player_path"
      assert_select "a[data-player-path][data-turbo-frame=player_path][href=?]",
                    play_standing_player_path(@tournament.slug, @winner)

      get play_standing_player_path(@tournament.slug, @winner)
      assert_response :success
      assert_select "turbo-frame#player_path" do
        assert_select "h3", text: @winner.name
        assert_select "[data-path-round='1']", 1 do
          assert_select "[data-path-result=win]", text: /Win/
          assert_select "b", text: "Round 1"
          assert_select "[data-path-where]", text: "Table 1, seat 1"
          # The round opens the whole table, seat by seat: the player in bold, the others lead to their own path.
          assert_select "details:not([open]) [data-path-seat]", 4
          assert_select "[data-path-seat='1'] b", text: @winner.name
          assert_select "[data-path-seat='1'] .path-won", 1
          assert_select "a[href=?]", play_standing_player_path(@tournament.slug, @loser), text: @loser.name
        end
      end

      get play_standing_player_path(@tournament.slug, @loser)
      assert_select "[data-path-result=loss]"
      # On a loss the trophy is beside who beat them.
      assert_select "[data-path-round='1'] .path-won", 1
      assert_select "[data-path-round='1'] [data-path-seat='1']", text: /#{Regexp.escape(@winner.name)}\s+Winner/
      assert_select "img", 0
    end

    test "a bye is a line with nothing to open" do
      round = @tournament.rounds.find_by!(number: 1)
      round.pods.each { |pod| pod.seatings.where(event_participant: @loser).delete_all }
      Result.where(event_participant: @loser).delete_all
      Advance.create!(round: round, event_participant: @loser)
      @tournament.update!(state: :finished)

      get play_standing_player_path(@tournament.slug, @loser)
      assert_select "[data-path-round='1'] .path-line [data-path-result=bye]"
      assert_select "[data-path-round='1'] details", 0
    end

    test "the path links the profile out of the dialog's frame, or says why there is none" do
      @tournament.update!(state: :finished)
      user = @winner.player.user
      user.update!(handle: "path-winner", visibility: "public")

      get play_standing_player_path(@tournament.slug, @winner)
      assert_select "a[data-path-profile=link][data-turbo-frame=_top][href=?]", profile_path("path-winner")

      user.update!(visibility: "private")
      get play_standing_player_path(@tournament.slug, @winner)
      assert_select "a[data-path-profile]", 0
      assert_select "[data-path-profile=private]", text: "This profile is private."

      @winner.player.update_columns(user_id: nil, guest_name: "Guest") # rubocop:disable Rails/SkipsModelValidations
      get play_standing_player_path(@tournament.slug, @winner)
      assert_select "[data-path-profile=none]", text: "This player has no profile."
    end

    test "the player who advances from the final reads Winner, the others Eliminated" do
      @tournament.update_columns(top_cut_size: 4) # rubocop:disable Rails/SkipsModelValidations
      final = @tournament.rounds.create!(type: SingleEliminationRound, number: 2)
      final.update!(published: true, started_at: 1.hour.ago)
      seats = final.pods.first.seatings.order(:order).map(&:event_participant)
      seats.each_with_index { |p, i| (i.zero? ? Advance : Eliminated).create!(round: final, event_participant: p) }
      final.update!(finished_at: Time.current)
      @tournament.update_columns(state: Tournament.states[:finished]) # rubocop:disable Rails/SkipsModelValidations

      get play_standing_player_path(@tournament.slug, seats.first)
      assert_select "[data-path-round='2']" do
        assert_select "b", text: "Finals"
        assert_select "[data-path-result=winner]", text: /Winner/
      end
      get play_standing_player_path(@tournament.slug, seats.last)
      assert_select "[data-path-round='2'] [data-path-result=eliminated]"
    end

    test "a player who missed the cut has no cut round in their path, not a bye" do
      @tournament.update_columns(top_cut_size: 4) # rubocop:disable Rails/SkipsModelValidations
      final = @tournament.rounds.create!(type: SingleEliminationRound, number: 2)
      final.update!(published: true, started_at: 1.hour.ago)
      seated = final.pods.flat_map(&:seatings).map(&:event_participant_id)
      out = @tournament.event_participants.where.not(id: seated).first
      Eliminated.find_or_create_by!(round: final, event_participant: out)
      final.update!(finished_at: Time.current)
      @tournament.update_columns(state: Tournament.states[:finished]) # rubocop:disable Rails/SkipsModelValidations

      get play_standing_player_path(@tournament.slug, out)
      assert_response :success
      assert_select "[data-path-round='1']"
      assert_select "[data-path-round='2']", 0
      assert_select "[data-path-result=bye]", 0
    end

    test "an unknown player, or one of another event, answers 404" do
      @tournament.update!(state: :finished)
      other = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))

      get play_standing_player_path(@tournament.slug, other.event_participants.first)
      assert_response :not_found
    end
  end
end
