# frozen_string_literal: true

require "test_helper"

module Play
  class TablesTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
    setup do
      @tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
      @round = @tournament.rounds.create!(type: SwissRound, number: 1)
      @round.update!(published: true, started_at: Time.current)
      @pod = @round.pods.order(:number).first
      @seats = @pod.event_participants.to_a
      @me = @seats[1]
    end

    test "a participant sees their table and seat, marked as You" do
      sign_in(@me)
      get play_me_path(@tournament.slug)

      assert_response :success
      assert_select "[data-table-number]", text: /#{@pod.number}/
      assert_select "[data-seat-number]", text: /2/
      assert_select "li[data-me]", text: /#{@me.name}.*You/m
      @seats.each { |seat| assert_includes response.body, seat.name }
      assert_select "[data-report-buttons] button", text: "I won"
      assert_select "button[data-call-judge]", text: "Call a judge"
      assert_select "nav[data-play-nav]"
    end

    test "a drawn table says Draw, a won one Finished" do
      won = @round.pods.order(:number).last
      TournamentBuilder.play_round!(@tournament, winners: { @pod.number => :draw, won.number => 0 })
      sign_in(@me)
      get play_me_path(@tournament.slug)
      assert_select "section.px-draw [data-report-status]", text: "Draw"

      sign_in(won.event_participants.first)
      get play_me_path(@tournament.slug)
      assert_select "section.px-draw", count: 0
      assert_select "[data-report-status]", text: "Finished"
    end

    # Call a judge only once the round has started; before that (waiting for pairings, or the
    # round published but not started) the button is not there.
    test "no Call a judge button before the round starts" do
      @round.update!(started_at: nil)
      sign_in(@me)
      get play_me_path(@tournament.slug)
      assert_select "[data-table-number]"
      assert_select "button[data-call-judge]", count: 0
    end

    test "no Call a judge button while waiting for pairings" do
      @round.destroy!
      sign_in(@me)
      get play_me_path(@tournament.slug)
      assert_response :success
      assert_select "button[data-call-judge]", count: 0
    end

    test "no Call a judge button when the event turned its Judge Center off" do
      @tournament.update!(judge_center_enabled: false)
      sign_in(@me)
      get play_me_path(@tournament.slug)
      assert_select "button[data-call-judge]", count: 0

      assert_no_difference -> { JudgeCall.count } do
        post play_judge_calls_path(@tournament.slug)
      end
    end

    test "My table offers the live counter unless the organizer turned it off" do
      sign_in(@me)
      get play_me_path(@tournament.slug)
      assert_select "[data-table-help] [data-open-clock]", 1
      assert_select "dialog.lcx [data-quadrant]", 4

      @tournament.update!(live_counter_enabled: false)
      get play_me_path(@tournament.slug)
      assert_select "[data-open-clock]", 0
      assert_select "dialog.lcx", 0
    end

    test "the table shows the round clock while the round runs" do
      sign_in(@me)
      get play_me_path(@tournament.slug)
      assert_select "#my_table [data-time-left] [data-controller=round-timer][data-round-timer-started-at-value]"

      @round.update!(started_at: nil)
      get play_me_path(@tournament.slug)
      assert_select "#my_table [data-time-left]", count: 0
    end

    test "the header shows the player as their picture; My profile is offered for a public profile only" do
      user = @me.player.user
      sign_in(@me)

      get play_me_path(@tournament.slug)
      assert_select "[data-topbar] [data-play-player] .sr-only", text: user.name
      assert_select "[data-user-menu-panel] a[href=?]", profile_path(user.handle)

      user.update!(visibility: "private")
      get play_me_path(@tournament.slug)
      assert_select "[data-user-menu-panel] a[href=?]", profile_path(user.handle), count: 0
    end

    test "commanders show only when the event allows it" do
      @me.update_columns(decklist: "Kinnan, Bonder Prodigy") # rubocop:disable Rails/SkipsModelValidations
      sign_in(@me)

      get play_me_path(@tournament.slug)
      assert_not_includes response.body, "Kinnan, Bonder Prodigy"

      @tournament.update!(show_commanders_in_standings: true)
      get play_me_path(@tournament.slug)
      assert_includes response.body, "Kinnan, Bonder Prodigy"
    end

    test "the report buttons show only once the round has started" do
      sign_in(@me)

      @round.update!(started_at: nil)
      get play_me_path(@tournament.slug)
      assert_select "[data-report-buttons]", count: 0

      @round.update!(started_at: Time.current)
      get play_me_path(@tournament.slug)
      assert_select "[data-report-buttons]"
    end

    test "I won and Draw report straight from the table page, no form in between" do
      sign_in(@me)
      get play_me_path(@tournament.slug)

      report = play_pod_report_path(@tournament.slug, @pod)
      assert_select "[data-report-buttons]" do
        assert_select "form[action='#{report}'] input[name=type][value=Win]"
        assert_select "form[action='#{report}'] input[name=winner_id][value='#{@me.id}']"
        assert_select "button", text: "I won"
        assert_select "form[action='#{report}'] input[name=type][value=Draw]"
        assert_select "button", text: "Draw"
      end
      assert_select "a", text: "Report result", count: 0
    end

    test "a cut table offers I won only (no draws in the cut)" do
      @tournament.update_columns(swiss_rounds_count: 1, top_cut_size: 4) # rubocop:disable Rails/SkipsModelValidations
      TournamentBuilder.play_round!(@tournament, winners: { 1 => 0, 2 => 0 })
      @tournament.update_column(:state, :single_elimination) # rubocop:disable Rails/SkipsModelValidations
      cut = @tournament.rounds.create!(type: SingleEliminationRound, number: 2)
      cut.update!(published: true, started_at: Time.current)
      me = cut.pods.first.event_participants.first
      sign_in(me)
      get play_me_path(@tournament.slug)

      assert_select "[data-report-buttons] button", text: "I won"
      assert_select "[data-report-buttons] button", text: "Draw", count: 0
    end

    test "once reported, the contest sits folded below the result, next to Call a judge" do
      Results::Apply.call(pod: @pod, type: "Win", winner: @seats[0])
      sign_in(@me)
      get play_me_path(@tournament.slug)

      assert_select "[data-report-buttons]", count: 0
      assert_select "[data-table-help] details[data-contest]" do
        assert_select "summary", text: "Something wrong? Contest the result"
        assert_select "input[name=reason]"
      end
      assert_select "[data-table-help] button[data-call-judge]"
    end

    test "once the table is done, the winner's row is marked, as on the pairings page" do
      Results::Apply.call(pod: @pod, type: "Win", winner: @seats[0])
      sign_in(@me)
      get play_me_path(@tournament.slug)

      assert_select "#my_table li[data-winner-row]", count: 1, text: /#{@seats[0].name}.*Winner/m
      assert_select "#my_table li[data-me][data-winner-row]", count: 0
    end

    test "someone not in the event is redirected" do
      outsider = User.create!(name: "Outsider", email_address: "out-#{SecureRandom.hex(3)}@example.com",
                              password: "password123")
      post session_path, params: { session: { email_address: outsider.email_address, password: "password123" } }

      get play_me_path(@tournament.slug)

      assert_redirected_to play_event_path(@tournament.slug)
      assert_equal I18n.t("play.not_a_participant"), flash[:bell_notice]
    end

    test "a dropped participant is redirected" do
      sign_in(@me)
      @me.update_column(:dropped, true) # rubocop:disable Rails/SkipsModelValidations

      get play_me_path(@tournament.slug)

      assert_redirected_to play_event_path(@tournament.slug)
    end

    # A player who really played but is out (knocked out, or the event over) got "Only players in
    # this event can open that page" from the My table button. The button shows only while the page opens, and a
    # stale link (a notification, an old tab) sends them to the standings with a notice under the bell.
    test "a knocked-out player has no My table button and is sent to the standings" do
      Eliminated.create!(round: @round, event_participant: @me)
      sign_in(@me)

      get play_event_path(@tournament.slug)
      assert_response :success
      assert_empty my_table_links_outside_the_bell

      get play_me_path(@tournament.slug)
      assert_redirected_to play_standings_path(@tournament.slug)
      assert_equal I18n.t("play.no_longer_playing"), flash[:bell_notice]
    end

    test "once the event is finished nobody gets My table, players are sent to the standings" do
      @tournament.update_column(:state, "finished") # rubocop:disable Rails/SkipsModelValidations
      sign_in(@me)

      get play_standings_path(@tournament.slug)
      assert_response :success
      assert_empty my_table_links_outside_the_bell

      get play_me_path(@tournament.slug)
      assert_redirected_to play_standings_path(@tournament.slug)
    end

    test "a player still in the event has the My table button" do
      sign_in(@me)
      get play_event_path(@tournament.slug)
      assert_select "[data-play-header-nav] a[href='#{play_me_path(@tournament.slug)}']", count: 1
    end

    test "someone not in the event has no My table button" do
      outsider = User.create!(name: "Outsider", email_address: "out-#{SecureRandom.hex(3)}@example.com",
                              password: "password123")
      post session_path, params: { session: { email_address: outsider.email_address, password: "password123" } }
      get play_event_path(@tournament.slug)
      assert_empty my_table_links_outside_the_bell
    end

    test "logged out goes to the sign-in page" do
      get play_me_path(@tournament.slug)

      assert_redirected_to new_session_path
    end

    test "without a published round the player waits for pairings" do
      @round.update!(published: false)
      sign_in(@me)

      get play_me_path(@tournament.slug)

      assert_response :success
      assert_includes response.body, "Waiting for pairings"
    end

    test "a player without a seat this round has a bye" do
      sign_in(@me)
      Seating.where(pod: @pod, event_participant: @me).delete_all
      Advance.create!(round: @pod.round, event_participant: @me)

      get play_me_path(@tournament.slug)

      assert_response :success
      assert_includes response.body, "You have a bye this round"
    end

    test "the page renders in Portuguese, with Draw as Empate" do
      sign_in(@me)

      get play_me_path(@tournament.slug, locale: "pt")

      assert_response :success
      assert_select "html[lang=pt]"
      assert_select "[data-report-buttons] button", text: "Ganhei"
      assert_select "span", text: "Mesa"

      get play_pod_report_new_path(@tournament.slug, @pod, locale: "pt")
      assert_response :success
      assert_select "button", text: "Empate"
    end

    test "a player of another event cannot open this event's pages" do
      other = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
      sign_in(other.event_participants.first)

      get play_me_path(@tournament.slug)

      assert_redirected_to play_event_path(@tournament.slug)
    end

    private

    # The header and menu buttons; a notification in the bell's pop-up (drawn with the page since 2026-12-15) may
    # still link to the table, and opening it sends a player who is out to the standings.
    def my_table_links_outside_the_bell
      css_select("a[href='#{play_me_path(@tournament.slug)}']")
        .reject { |link| link.ancestors.any? { |node| node["id"] == "notifications-popover" } }
    end

    def sign_in(participant)
      user = participant.player.user
      user.update!(password: "password123")
      post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
    end
  end
end
