# frozen_string_literal: true

require "test_helper"

module Organizer
  # A site admin opens Organizer mode on an event they do not work at, to see what its organizer sees: every page,
  # and nothing that changes it. Every address is tried, so a new one is tried too.
  class AdminLookTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
    ROWS = [Event, Round, Pod, Seating, Result, EventParticipant, Infraction, JudgeCall, JudgeCallMute, JudgeMark,
            JudgeNote, DeckCheck, EventStaff, EventInvitation, EventMessage, Notification, LeagueTable,
            LeagueTableSeat, LeagueDiscordLink, EventCollaboration, RoadTicket].freeze

    setup do
      @admin = users(:admin_user)
      @admin.update!(password: "password123")
      @event = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
      @round = @event.rounds.create!(type: SwissRound, number: 1)
      @round.update!(published: true, started_at: Time.current)
      @pod = @round.pods.order(:number).first
      @player = @pod.event_participants.first
      JudgeCalls::Open.call(event: @event, pod: @pod, reason: "Rules question")
      JudgeCall.update_all(updated_at: 1.hour.ago) # rubocop:disable Rails/SkipsModelValidations
      @league = LeagueBuilder.build(players: 8, organizer: event_organizers(:standard_organizer), state: :play)
      @game = LeagueBuilder.fill_table!(@league, @league.event_participants.order(:created_at).first(4))
      assert_nil @admin.staff_role_for(@event)
      sign_in(@admin)
    end

    test "every page of a tournament opens as its organizer has it, and opening it changes nothing" do
      before = rows
      tournament_pages.each do |path|
        get path
        assert_response :success, path
      end
      assert_equal before, rows
    end

    test "the infraction document of one that is over" do
      @event.update_columns(state: Tournament.states[:finished]) # rubocop:disable Rails/SkipsModelValidations
      get organizer_tournament_infraction_document_path(@event)
      assert_response :success
    end

    test "every page of a league too" do
      before = rows
      tabs = %w[tables players feed standings details edit staff judge discord]
      (tabs.map { |tab| organizer_league_path(@league, tab: tab) } + [
        organizer_league_player_path(@league, @league.event_participants.first)
      ]).each do |path|
        get path
        assert_response :success, path
      end
      assert_equal before, rows
    end

    test "each page says it is only to look, with the way back to the admin's page of the event" do
      [organizer_tournament_path(@event), organizer_tournament_round_path(@event, @round),
       organizer_tournament_judge_calls_path(@event), organizer_tournament_staff_index_path(@event)].each do |path|
        get path
        assert_select "[data-admin-view] a[href=?]", admin_event_path(@event)
      end
      get organizer_league_path(@league)
      assert_select "[data-admin-view] a[href=?]", admin_event_path(@league)
    end

    test "nothing can be changed, by any address of a tournament or a league" do
      { "/organizer/tournaments/:" => @event, "/organizer/leagues/:" => @league }.each do |start, event|
        routes = routes_from(start) { |route| route.verb != "GET" }
        assert_operator routes.size, :>=, 30
        before = rows
        routes.each do |route|
          process(route.verb.downcase.to_sym, address(route, event),
                  params: { round: { action: "close" }, type: "Win", winner_id: @player.id, reason: "x" })
          assert_response :redirect, "#{route.verb} #{route.path.spec}"
          assert_equal I18n.t("organizer.admin_look.only_look"), flash[:alert], "#{route.verb} #{route.path.spec}"
        end
        assert_equal before, rows
      end
    end

    test "a refused button leaves the page where it was" do
      here = organizer_tournament_round_url(@event, @round)
      patch organizer_tournament_round_path(@event, @round), params: { round: { action: "close" } },
                                                             headers: { "HTTP_REFERER" => here }
      assert_redirected_to here
    end

    test "every tab of the organizer is there, and the way back is to the admin's list" do
      get organizer_tournament_path(@event)
      assert_select "a[href=?]", organizer_tournament_staff_index_path(@event)
      assert_select "a.co-back[href=?]", admin_events_path
      get organizer_league_path(@league)
      assert_select "a.co-back[href=?]", admin_events_path
    end

    test "the league's Discord is not connected from here" do
      get connect_organizer_league_discord_path(@league)
      assert_redirected_to organizer_league_path(@league)
      assert_equal I18n.t("organizer.admin_look.only_look"), flash[:alert]
    end

    test "the ways in: the admin's page of the event, and the event's own page" do
      [@event, @league].each do |event|
        get admin_event_path(event)
        assert_select "a[href=?]", url_for([:organizer, event, { only_path: true }])
      end
      get play_event_path(@event.slug)
      assert_select "a[data-admin-look][href^=?]", organizer_tournament_path(@event)
      assert_select "a[data-manage-event]", 0
      get league_path(@league.slug)
      assert_select "a[data-admin-look][href^=?]", organizer_league_path(@league)
    end

    test "an event a computer is running is not taken back from here" do
      NoInternet::Hold.take(@event, by: users(:organizer_user))
      get organizer_tournament_path(@event)
      assert_select "[data-no-internet-held]"
      assert_select "form[data-no-internet-take-back], a[data-no-internet-open]", 0
    end

    test "no link to a public page that does not open for them" do
      @event.update_columns(state: Tournament.states[:canceled]) # rubocop:disable Rails/SkipsModelValidations
      @league.update_columns(state: League.states[:draft]) # rubocop:disable Rails/SkipsModelValidations
      get organizer_tournament_path(@event)
      assert_select "a[href=?]", play_event_path(@event.slug), 0
      assert_select "[data-hero-menu]", 0
      get organizer_league_path(@league)
      assert_select "a[href=?]", league_path(@league.slug), 0
    end

    test "an older league played another way leads back to the admin's list too" do
      @league.update_columns(play_mode: League.play_modes[:pickup]) # rubocop:disable Rails/SkipsModelValidations
      get organizer_league_path(@league)
      assert_select "[data-admin-view]"
      assert_select "a[href=?]", organizer_leagues_path, 0
      assert_select "a[href=?]", admin_events_path
    end

    test "the preview of an admin's own event shows no way in" do
      EventOrganizer.create!(user: @admin)
      EventStaff.create!(event: @event, user: @admin, role: "organizer")
      [preview_organizer_tournament_path(@event), preview_organizer_tournaments_path,
       preview_organizer_leagues_path].each do |path|
        get path
        assert_response :success
        assert_select "a[data-admin-look]", 0, path
      end
    end

    test "a draft opens too" do
      @event.update_columns(state: Tournament.states[:draft]) # rubocop:disable Rails/SkipsModelValidations
      get organizer_tournament_path(@event)
      assert_response :success
    end

    test "an admin with a role in the event has that role, as before" do
      EventStaff.create!(event: @event, user: @admin, role: "organizer")
      get organizer_tournament_path(@event)
      assert_select "[data-admin-view]", 0
      patch extra_time_organizer_tournament_round_pod_path(@event, @round, @pod), params: { custom: 2 }
      assert_equal 2, @pod.reload.extra_time
    end

    test "nobody else gets in: not an organizer of other events, not a player, not an admin no more" do
      rival = User.create!(name: "Rival", email_address: "rival@example.com", password: "password123")
      EventOrganizer.create!(user: rival)
      @admin.update!(admin: false)
      [rival, @player.player.user.tap { |user| user.update!(password: "password123") }, @admin].each do |user|
        sign_in(user)
        [*tournament_pages, organizer_league_path(@league)].each do |path|
          get path
          assert_response :redirect, path
        end
        get play_event_path(@event.slug)
        assert_select "a[data-admin-look]", 0
      end
    end

    private

    def sign_in(user)
      post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
    end

    def tournament_pages # rubocop:disable Metrics/AbcSize, Metrics/MethodLength
      [organizer_tournament_path(@event), edit_organizer_tournament_path(@event),
       preview_organizer_tournament_path(@event), organizer_tournament_staff_index_path(@event),
       organizer_tournament_invitations_path(@event),
       organizer_tournament_event_participants_path(@event, layout: "application"),
       organizer_tournament_event_participants_path(@event),
       organizer_tournament_round_path(@event, @round), print_organizer_tournament_round_path(@event, @round),
       slips_organizer_tournament_round_path(@event, @round), organizer_tournament_judge_calls_path(@event),
       organizer_tournament_judge_sheet_path(@event, @player), organizer_tournament_table_sheet_path(@event, @pod),
       organizer_tournament_infraction_log_path(@event),
       organizer_tournament_event_participant_infractions_path(@event, @player),
       new_organizer_tournament_event_participant_path(@event),
       new_organizer_tournament_infraction_path(@event, player_id: @player.player_id),
       new_organizer_tournament_round_pod_result_path(@event, @round, @pod),
       new_organizer_tournament_deck_check_path(@event, participant_id: @player.id),
       *%w[players melee standings rounds pairings].map do |kind|
         "/organizer/tournaments/#{@event.id}/export/#{kind}.csv"
       end,
       "/organizer/tournaments/#{@event.id}/export/sheet"]
    end

    def routes_from(start)
      Rails.application.routes.routes.select do |route|
        route.verb.present? && route.defaults[:controller].present? && route.path.spec.to_s.start_with?(start) &&
          yield(route)
      end
    end

    def address(route, event) # rubocop:disable Metrics/AbcSize
      id = { "organizer/rounds" => @round.id, "organizer/pods" => @pod.id,
             "organizer/event_participants" => @player.id }.fetch(route.defaults[:controller], SecureRandom.uuid)
      id = event.id if route.path.spec.to_s.match?(%r{\A/organizer/(tournaments|leagues)/:id})
      known = { id: id, tournament_id: event.id, league_id: event.id, round_id: @round.id, pod_id: @pod.id,
                event_participant_id: @player.id }
      route.format(route.required_parts.index_with { |part| known.fetch(part) { SecureRandom.uuid } })
    end

    def rows = ROWS.map { |model| [model.name, model.unscoped.count, model.unscoped.maximum(:updated_at)] }
  end
end
