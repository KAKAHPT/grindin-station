# frozen_string_literal: true

require "test_helper"

module Organizer
  class TournamentsControllerTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
    setup do
      post session_path,
           params: { session: { email_address: users(:organizer_user).email_address, password: "password123" } }
    end

    test "the new form has no structure suggestion before anyone registers" do
      get new_organizer_tournament_path
      assert_response :success
      assert_not_includes response.body, "Suggested for"
    end

    test "an invalid tournament re-renders the form with 422 instead of redirecting" do
      assert_no_difference -> { Tournament.count } do
        post organizer_tournaments_path, params: {
          tournament: { name: "Inválido", start_time: 1.day.from_now, end_time: 2.days.from_now, round_minutes: 0 }
        }
      end
      assert_response :unprocessable_entity
      assert_select "form[action='#{organizer_tournaments_path}']"
    end

    test "starting leaves out the enrolled players without check-in, after naming them in the confirmation" do
      tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer),
                                           state: :registration_closed)
      absent = tournament.event_participants.order(:id).first(2)
      tournament.event_participants.where.not(id: absent.map(&:id)).find_each { |p| p.update!(checked_in: true) }

      get organizer_tournament_path(tournament)
      assert_select "form button[data-turbo-confirm*='2 without check-in']"
      absent.each { |p| assert_select "form button[data-turbo-confirm*=?]", p.name }

      patch organizer_tournament_path(tournament), params: { tournament: { state: "swiss" } }

      assert tournament.reload.swiss?
      assert_equal(%w[no_show no_show], absent.map { |p| p.reload.drop_reason })
      seated = tournament.rounds.first.pods.flat_map { |pod| pod.seatings.map(&:event_participant_id) }
      assert_equal 6, seated.size
      assert_empty seated & absent.map(&:id)
    end

    test "an event that never used check-in starts with everyone, with the plain confirmation" do
      tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer),
                                           state: :registration_closed)

      get organizer_tournament_path(tournament)
      assert_select "form button[data-turbo-confirm=?]", I18n.t("organizer.shell.confirm_start")
      patch organizer_tournament_path(tournament), params: { tournament: { state: "swiss" } }

      assert_equal 8, tournament.reload.event_participants.count(&:enrolled?)
    end

    test "a judge moves the tournament to swiss but cannot open Settings; a staff organizer can" do
      tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer),
                                           state: :registration_closed)
      co_organizer, judge =
        %w[organizer judge].map do |role|
          user = User.create!(name: role, email_address: "#{role}-#{SecureRandom.hex(3)}@example.com",
                              password: "password123")
          EventStaff.create!(event: tournament, user: user, role: role)
          user
        end

      sign_in(judge)
      get edit_organizer_tournament_path(tournament)
      assert_redirected_to organizer_root_path
      patch organizer_tournament_path(tournament), params: { tournament: { state: "swiss" } }
      assert tournament.reload.swiss?

      sign_in(co_organizer)
      get edit_organizer_tournament_path(tournament)
      assert_response :success
      patch organizer_tournament_path(tournament), params: { tournament: { name: "Renamed by staff" } }
      assert_equal "Renamed by staff", tournament.reload.name
      assert_equal 1, tournament.rounds.count
    end

    test "the tournament Settings turn the live counter off" do
      tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
      get edit_organizer_tournament_path(tournament)
      assert_select "input[type=checkbox][name='tournament[live_counter_enabled]'][checked]"

      patch organizer_tournament_path(tournament), params: { tournament: { live_counter_enabled: "0" } }
      assert_not tournament.reload.live_counter_enabled
    end

    test "the new form offers the format, and the match length for 1v1 behind the format-fields toggle" do
      get new_organizer_tournament_path

      assert_select "form[data-controller~=format-fields]" do
        assert_select "select[name='tournament[format]']", count: 0
        assert_select "select[name='tournament[game_format]']:not([disabled])" do
          assert_select "option", Event::GAME_FORMATS.size
          assert_select "option[value=commander][selected]", text: "cEDH"
          assert_select "option[value=legacy]", text: "Legacy"
        end
        assert_select "[data-format-fields-target=matchGames][hidden] select[name='tournament[match_games]']" do
          assert_select "option[value='3']", text: "Best of 3"
          assert_select "option[value='1']", text: "Best of 1"
        end
        assert_select "input[name='tournament[points_win]'][data-format-fields-target=points][value='7']"
      end
    end

    test "a 1v1 best-of-one tournament is created from the form" do
      assert_difference -> { Tournament.count } do
        post organizer_tournaments_path, params: {
          tournament: { name: "Duelos", start_time: 1.day.from_now, end_time: 2.days.from_now,
                        format: "one_v_one", match_games: "1", game_format: "pauper",
                        points_win: 3, points_draw: 1, points_loss: 0, points_bye: 3 }
        }
      end

      tournament = Tournament.find_by!(name: "Duelos")
      assert_equal ["one_v_one", 1, 3, "pauper"],
                   [tournament.format, tournament.match_games, tournament.points_win, tournament.game_format]
    end

    test "the Format select alone decides pods or 1v1 on creation" do
      post organizer_tournaments_path, params: {
        tournament: { name: "Legacy Night", start_time: 1.day.from_now, end_time: 2.days.from_now,
                      game_format: "legacy" }
      }
      legacy = Tournament.find_by!(name: "Legacy Night")
      assert_equal %w[one_v_one legacy], [legacy.format, legacy.game_format]

      post organizer_tournaments_path, params: {
        tournament: { name: "Pods Night", start_time: 1.day.from_now, end_time: 2.days.from_now,
                      game_format: "commander" }
      }
      pods = Tournament.find_by!(name: "Pods Night")
      assert_equal %w[multiplayer commander], [pods.format, pods.game_format]

      get edit_organizer_tournament_path(pods)
      assert_select "select[name='tournament[game_format]']:not([disabled])" do
        assert_select "option", Event::POD_FORMATS.size
        assert_select "option[value=commander][selected]"
      end
    end

    test "a bracket or casual tournament is pods, and an existing event can change its format at any time" do
      post organizer_tournaments_path, params: {
        tournament: { name: "Bracket Night", start_time: 1.day.from_now, end_time: 2.days.from_now,
                      game_format: "bracket_3" }
      }
      event = Tournament.find_by!(name: "Bracket Night")
      assert_equal %w[multiplayer bracket_3 bracket_3], [event.format, event.game_format, event.play]

      event.update_columns(state: Tournament.states[:finished]) # rubocop:disable Rails/SkipsModelValidations
      patch organizer_tournament_path(event), params: { tournament: { game_format: "casual" } }
      assert_equal "casual", event.reload.game_format

      patch organizer_tournament_path(event), params: { tournament: { game_format: "legacy" } }
      assert_equal %w[multiplayer commander], [event.reload.format, event.game_format]
    end

    test "Settings shows the game format for 1v1, saves it, and locks it once the swiss starts" do
      duel = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                     state: :registration_open, format: "one_v_one")

      get edit_organizer_tournament_path(duel)
      assert_select "label[for=tournament_game_format]", text: "Format"
      assert_select "select[name='tournament[game_format]']:not([disabled])" do
        assert_select "option[value=commander]", 0
        assert_select "option[value=standard][selected]"
      end

      patch organizer_tournament_path(duel), params: { tournament: { game_format: "legacy" } }
      assert_redirected_to organizer_tournament_path(duel)
      assert_equal "legacy", duel.reload.game_format

      running = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                        format: "one_v_one")
      get edit_organizer_tournament_path(running)
      assert_select "select[name='tournament[game_format]'][disabled]"

      patch organizer_tournament_path(running), params: { tournament: { game_format: "modern" } }
      assert_response :unprocessable_entity
      assert_includes response.body, "Format cannot change once the tournament has started"
      assert_equal "standard", running.reload.game_format
    end

    test "the Overview and the header name the game format" do
      duel = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                     state: :registration_open, format: "one_v_one")
      duel.update!(game_format: "legacy")

      get organizer_tournament_path(duel)
      assert_select "[data-overview-format] dl > div", text: /Legacy/
      assert_select "[data-tournament-hero] .co-sub", text: /· Legacy · Bo3\s*\z/

      pods = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                     state: :registration_open)
      get organizer_tournament_path(pods)
      assert_select "[data-overview-format] dl > div", text: /cEDH/
    end

    test "Settings shows the country after the address and saves it" do
      tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                           state: :registration_open)

      get edit_organizer_tournament_path(tournament)
      assert_operator response.body.index("tournament[address]"), :<, response.body.index("tournament[country]")
      assert_select "select[name='tournament[country]'] option[value=PT]"

      patch organizer_tournament_path(tournament), params: { tournament: { country: "pt" } }
      assert_redirected_to organizer_tournament_path(tournament)
      assert_equal "PT", tournament.reload.country
    end

    test "a tournament created without a country takes the organizer's" do
      users(:organizer_user).update!(country: "PT")

      post organizer_tournaments_path, params: {
        tournament: { name: "Sem país", start_time: 1.day.from_now, end_time: 2.days.from_now }
      }

      assert_equal "PT", Tournament.find_by!(name: "Sem país").country
    end

    test "the edit form shows the format locked and keeps the match length visible for 1v1" do
      tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                           state: :registration_open, format: "one_v_one")

      get edit_organizer_tournament_path(tournament)

      assert_response :success
      assert_select "select[name='tournament[format]']", count: 0
      assert_select "select[name='tournament[game_format]'] option[value=commander]", count: 0
      assert_select "[data-format-fields-target=matchGames]:not([hidden]) select[name='tournament[match_games]']"
    end

    test "Settings asks for Featured (an admin approves) and withdraws the request" do
      tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                           state: :registration_open)

      get edit_organizer_tournament_path(tournament)
      assert_select "input[type=checkbox][name='tournament[featured_requested]']:not([checked])"
      assert_select "label.switch-row", text: /Ask to be featured/
      assert_select ".form-help", text: /A site admin approves it first/

      patch organizer_tournament_path(tournament), params: { tournament: { featured_requested: "1" } }
      assert_redirected_to organizer_tournament_path(tournament)
      assert tournament.reload.featured_requested?
      assert_not tournament.featured?

      patch organizer_tournament_path(tournament), params: { tournament: { featured_requested: "0" } }
      assert_not tournament.reload.featured_requested?
    end

    test "Settings has a Standings group whose three display options save" do
      tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                           state: :registration_open)
      tournament.update_columns(decklist_rule: "organizer") # rubocop:disable Rails/SkipsModelValidations

      get edit_organizer_tournament_path(tournament)
      assert_select "h2.form-section", text: "Standings"
      { show_beaten_in_standings: "Show the Beaten column", show_unique_in_standings: "Show the Unique column",
        hide_standings_until_finished: "Hide standings until the tournament ends" }.each do |attribute, label|
        assert_select "input[type=checkbox][name='tournament[#{attribute}]']:not([checked])"
        assert_select "label.switch-row span", text: label
      end
      assert_select ".form-help", text: "Organizer mode always shows everything."
      assert_operator response.body.index("tournament[show_decklists]"), :<,
                      response.body.index("tournament[show_beaten_in_standings]")

      patch organizer_tournament_path(tournament), params: { tournament: {
        show_beaten_in_standings: "1", show_unique_in_standings: "1", hide_standings_until_finished: "1"
      } }
      assert_redirected_to organizer_tournament_path(tournament)
      tournament.reload
      assert tournament.show_beaten_in_standings
      assert tournament.show_unique_in_standings
      assert tournament.hide_standings_until_finished
    end

    test "a judge cannot feature the tournament" do
      tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                           state: :registration_open)
      judge = User.create!(name: "Judge", email_address: "judge-#{SecureRandom.hex(3)}@example.com",
                           password: "password123")
      EventStaff.create!(event: tournament, user: judge, role: "judge")

      sign_in(judge)
      patch organizer_tournament_path(tournament), params: { tournament: { featured_requested: "1", name: "Renamed" } }

      assert_redirected_to organizer_tournament_path(tournament)
      assert_not tournament.reload.featured_requested?
      assert_not_equal "Renamed", tournament.name
    end

    test "a tampered update cannot switch the format" do
      tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                           state: :registration_open)

      patch organizer_tournament_path(tournament), params: { tournament: { format: "one_v_one", name: "Renomeado" } }

      assert_redirected_to organizer_tournament_path(tournament)
      assert_equal ["multiplayer", "Renomeado"], tournament.reload.values_at(:format, :name)
    end

    test "a mid-swiss update cannot switch the match length" do
      tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                           format: "one_v_one")

      patch organizer_tournament_path(tournament), params: { tournament: { match_games: "1" } }

      assert_response :unprocessable_entity
      assert_equal 3, tournament.reload.match_games
    end

    test "a mid-swiss update cannot step back to registration_closed nor reopen the points" do
      tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
      assert tournament.swiss?

      patch organizer_tournament_path(tournament),
            params: { tournament: { state: "registration_closed", points_win: "10" } }

      assert_response :unprocessable_entity
      tournament.reload
      assert tournament.swiss?
      assert_equal 7, tournament.points_win
    end

    test "the organizer picks the pairing mode before the swiss; once the swiss starts it is locked" do
      tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                           state: :registration_open)

      patch organizer_tournament_path(tournament), params: { tournament: { pairing_mode: "power" } }
      assert_redirected_to organizer_tournament_path(tournament)
      assert tournament.reload.power_pairing?

      running = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
      patch organizer_tournament_path(running), params: { tournament: { pairing_mode: "random" } }
      assert_response :unprocessable_entity
      assert_includes response.body, "Pairing cannot change once the tournament has started"
      assert running.reload.swiss_pairing?
    end

    test "Settings offers the pairing mode with its help for multiplayer, disabled once locked, hidden for 1v1" do
      tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                           state: :registration_open)

      get edit_organizer_tournament_path(tournament)
      assert_select "[data-format-fields-target=pairing]:not([hidden])" do
        assert_select "label[for=tournament_pairing_mode]", text: "Pairing"
        assert_select "select[name='tournament[pairing_mode]']:not([disabled])" do
          assert_select "option[value=swiss][selected]", text: "Swiss pods"
          assert_select "option[value=power]", text: "Power pods"
          assert_select "option[value=random]", text: "Random pods"
        end
        assert_select ".form-help[data-option=swiss]:not([hidden])", text: /\APods by record/
        assert_select ".form-help[data-option=power][hidden]", text: /\AStrict top-down by standings every round/
        assert_select ".form-help[data-option=random][hidden]", text: /\ARecords are ignored/
      end

      running = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
      get edit_organizer_tournament_path(running)
      assert_select "select[name='tournament[pairing_mode]'][disabled]"

      duel = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                     state: :registration_open, format: "one_v_one")
      get edit_organizer_tournament_path(duel)
      assert_select "[data-format-fields-target=pairing][hidden] select[name='tournament[pairing_mode]']"
    end

    test "the organizer picks the uneven field before the swiss; once the swiss starts it is locked" do
      tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                           state: :registration_open)

      patch organizer_tournament_path(tournament), params: { tournament: { uneven_field: "byes" } }
      assert_redirected_to organizer_tournament_path(tournament)
      assert tournament.reload.byes?

      running = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
      patch organizer_tournament_path(running), params: { tournament: { uneven_field: "byes" } }
      assert_response :unprocessable_entity
      assert_includes response.body, "Uneven field cannot change once the tournament has started"
      assert running.reload.pods_of_three?
    end

    test "Settings offers the uneven field with its help for multiplayer, disabled once locked, hidden for 1v1" do
      tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                           state: :registration_open)

      get edit_organizer_tournament_path(tournament)
      assert_select "[data-format-fields-target=pairing]:not([hidden])" do
        assert_select "label[for=tournament_uneven_field]", text: "Uneven field"
        assert_select "select[name='tournament[uneven_field]']:not([disabled])" do
          assert_select "option[value=pods_of_three][selected]", text: "Pods of 3"
          assert_select "option[value=byes]", text: "Byes"
        end
        assert_select ".form-help[data-option=pods_of_three]:not([hidden])", text: "The last tables seat three players."
        assert_select ".form-help[data-option=byes][hidden]", text: /\AOne or two players left over get a bye/
      end
      assert_select "[data-format-fields-target=byeHelp]:not([hidden])", text: "Only used with byes."

      running = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
      get edit_organizer_tournament_path(running)
      assert_select "select[name='tournament[uneven_field]'][disabled]"

      duel = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                     state: :registration_open, format: "one_v_one")
      get edit_organizer_tournament_path(duel)
      assert_select "[data-format-fields-target=pairing]:not([hidden]) select[name='tournament[uneven_field]']",
                    count: 0
      assert_select "[data-format-fields-target=pairing][hidden] select[name='tournament[uneven_field]']"
      assert_select "[data-format-fields-target=byeHelp][hidden]"
    end

    # A new event says only what nobody could guess; the rest shows once there is something to lose.
    test "the link's and the time zone's help differ between a new and a saved event" do
      get new_organizer_tournament_path
      assert_select "[data-event-link] .form-help", text: /Empty: made from the name\.\z/
      assert_select "[data-controller=event-zone] .form-help", 0

      get edit_organizer_tournament_path(TournamentBuilder.build(players: 0, state: :registration_open,
                                                                 organizer: event_organizers(:standard_organizer)))
      assert_select "[data-event-link] .form-help", text: /Links already shared keep working\.\z/
      assert_select "[data-controller=event-zone] .form-help", text: "Changing it keeps the hours as typed."
    end

    test "the Overview names the uneven field, multiplayer only" do
      tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                           state: :registration_open)
      tournament.update!(uneven_field: "byes")

      get organizer_tournament_path(tournament)
      assert_select "[data-overview-format] dl > div", text: /Uneven field\s*Byes/

      duel = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                     state: :registration_open, format: "one_v_one")
      get organizer_tournament_path(duel)
      assert_select "[data-overview-format] dl > div", text: /Uneven field/, count: 0
    end

    test "the Overview names the pairing mode, multiplayer only" do
      tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                           state: :registration_open)
      tournament.update!(pairing_mode: "power")

      get organizer_tournament_path(tournament)
      assert_select "[data-overview-format] dl > div", text: /Pairing\s*Power pods/

      duel = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                     state: :registration_open, format: "one_v_one")
      get organizer_tournament_path(duel)
      assert_select "[data-overview-format] dl > div", text: /Pairing/, count: 0
    end

    test "the index shows the active tournaments as cards with state chips and the Active/Past switch" do
      active = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                       state: :registration_open)
      past = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer), state: :finished)

      get organizer_tournaments_path

      assert_response :success
      assert_select "[data-tournaments-filter] a.seg-on", text: "Active"
      assert_select "[data-tournaments-filter] a[href=?]", organizer_tournaments_path(past: 1), text: "Past"
      assert_select "a[data-create-kind=tournaments][href=?]", new_organizer_tournament_path, text: /New tournament/
      assert_select "##{ActionView::RecordIdentifier.dom_id(active, :card)}" do
        assert_select "[data-state-chip=registration_open]", text: /Registration open/
        assert_select "a[href=?]", organizer_tournament_event_participants_path(active, layout: "application"),
                      text: "Edit"
        assert_select "a", count: 2 # the name and Edit
      end
      assert_select "##{ActionView::RecordIdentifier.dom_id(past, :card)}", 0
      assert_no_legacy_classes

      get organizer_tournaments_path(past: 1)
      assert_select "[data-tournaments-filter] a.seg-on", text: "Past"
      assert_select "##{ActionView::RecordIdentifier.dom_id(past, :card)} [data-state-chip=finished]"
      assert_select "##{ActionView::RecordIdentifier.dom_id(active, :card)}", 0
    end

    test "the tournament page is the Overview tab of the shell: banner, six tabs, counters, format, lately" do
      tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                           state: :registration_open)
      tournament.update!(price: 10, currency: "euro")
      JudgeCall.create!(event: tournament, reason: "rules")

      get organizer_tournament_path(tournament)

      assert_response :success
      assert_select "[data-tournament-hero]" do
        assert_select ".co-sub", text: /Registration open · cEDH/
        assert_select "a[href=?][target=_blank]", play_event_path(tournament.slug), text: /\AView public page/
        assert_select "form input[name='tournament[state]'][value=registration_closed]"
        assert_select "input[name='tournament[state]'][value=canceled]", 0
      end
      assert_tabs active: "Overview", open_calls: 1
      assert_select "[data-tournament-hero] a[data-open-clock][data-controller=popup][href=?]",
                    play_screen_path(tournament.slug), text: /Open clock/
      assert_select "[data-overview-next]", text: /\A\s*Registration is open\s*Close registration\s*\z/
      assert_select "[data-overview-next] form input[name='tournament[state]'][value=registration_closed]"
      assert_select "[data-overview-counters] > div", 4
      assert_select "[data-overview-format]", text: /Swiss rounds\s*\d+ × 75 min/
      assert_select "[data-tournament-hero] dl", 0
      assert_select "[data-overview-lately]", text: /Judge called/
      assert_select "[data-overview-counters]", text: /unpaid/i
      assert_select "[data-overview] .card, [data-overview] table", count: 0
      assert_select "[data-overview-next]", text: /without a decklist/, count: 0
      assert_no_legacy_classes
    end

    test "the Overview's next step follows the state: Go to rounds while it runs, the standings once finished" do
      tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
      round = tournament.rounds.create!(type: SwissRound, number: 1)

      get organizer_tournament_path(tournament)
      assert_select "[data-overview-next]", text: /A round is ready to publish/
      round.update!(published: true)
      get organizer_tournament_path(tournament)
      assert_select "[data-overview-next]", text: /\A\s*The Swiss rounds are running\s*Go to rounds\s*\z/
      assert_select "[data-overview-format]", text: /Swiss rounds\s*0 of \d+ played · 75 min/
      rounds = organizer_tournament_round_path(tournament, round)
      assert_select "[data-overview-next] a[href=?]", rounds, text: "Go to rounds"

      round.update_columns(finished_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
      tournament.update!(state: :finished)
      get organizer_tournament_path(tournament)
      assert_select "[data-overview-next]", text: /The tournament is finished\s*The files for reporting are below\./
      assert_select "[data-overview-format]", text: /Swiss rounds\s*1 of \d+ played · 75 min/
      assert_select "[data-overview-next] a[href=?]", play_standings_path(tournament.slug), text: "View final standings"

      tournament.update_columns(state: Tournament.states[:canceled]) # rubocop:disable Rails/SkipsModelValidations
      get organizer_tournament_path(tournament)
      assert_select "[data-overview-next]", count: 0
    end

    test "the Overview says when registration opens while its time is still to come, and what a draft means" do
      tournament = TournamentBuilder.build(players: 0, organizer: event_organizers(:standard_organizer),
                                           state: :registration_open)
      tournament.update!(registration_opens_at: 1.day.from_now, start_time: 2.days.from_now, end_time: 3.days.from_now)
      get organizer_tournament_path(tournament)
      assert_select "[data-overview-next] h2", text: /\AOpens \d+ \w+, \d\d:\d\d\z/

      tournament.update_columns(state: Tournament.states[:draft]) # rubocop:disable Rails/SkipsModelValidations
      get organizer_tournament_path(tournament)
      assert_select "[data-overview-next]", text: /The event is a draft\s*Players cannot see it or register\./
    end

    test "a caster, who sees no files, is not told about them once the tournament is finished" do
      tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
      tournament.update!(state: :finished)
      caster = User.create!(name: "Caster", email_address: "caster-#{SecureRandom.hex(3)}@example.com",
                            password: "password123")
      EventStaff.create!(event: tournament, user: caster, role: "caster")
      post session_path, params: { session: { email_address: caster.email_address, password: "password123" } }

      get organizer_tournament_path(tournament)
      assert_select "[data-overview-next]", text: /\A\s*The tournament is finished\s*View final standings\s*\z/
      assert_select "[data-overview-export]", 0
    end

    test "the Overview says how many wait only when someone does" do
      tournament = TournamentBuilder.build(players: 5, organizer: event_organizers(:standard_organizer),
                                           state: :registration_open)

      get organizer_tournament_path(tournament)
      assert_select "[data-overview-counters]", text: /waitlist/, count: 0

      tournament.event_participants.last.update_columns(waitlisted: true) # rubocop:disable Rails/SkipsModelValidations
      get organizer_tournament_path(tournament)
      assert_select "[data-overview-counters] > div:first-child", text: /4.*registered\s*1 on the waitlist/m
    end

    test "a free tournament's Overview has no unpaid counter, and a drop shows under Lately" do
      tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                           state: :registration_open)
      tournament.event_participants.first.update!(dropped: true, dropped_at: Time.current)

      get organizer_tournament_path(tournament)

      assert_select "[data-overview-counters] > div", 3
      assert_select "[data-overview-counters]", text: /unpaid/i, count: 0
      assert_select "[data-overview-lately]", text: /dropped/
    end

    test "the Overview Export card lists the files and shows pairings only once a round is published" do
      tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))

      get organizer_tournament_path(tournament)
      assert_select "[data-overview-export] li", 2
      assert_select "[data-overview-export] a[href=?]", export_players_organizer_tournament_path(tournament),
                    text: /Download/
      assert_select "[data-overview-export] a[href=?]", export_melee_organizer_tournament_path(tournament)
      assert_select "[data-overview-export] p", text: /EventLink has no results import/

      round = tournament.rounds.create!(type: SwissRound, number: 1)
      get organizer_tournament_path(tournament)
      assert_select "[data-overview-export] li", 5
      assert_select "[data-overview-export] a[href=?]", export_pairings_organizer_tournament_path(tournament), 0
      sheet = export_sheet_organizer_tournament_path(tournament)
      assert_select "[data-overview-export] a[href=?][target=_blank]", sheet,
                    text: /\A\s*Results sheet for manual entry\s*Open\s*\z/

      round.update!(published: true)
      get organizer_tournament_path(tournament)
      assert_select "[data-overview-export] li", 6
      assert_select "[data-overview-export]", text: /TopDeck pairings import/
      assert_select "[data-overview-export] a[href=?]", export_pairings_organizer_tournament_path(tournament)
      assert_no_legacy_classes
    end

    test "Roster, Rounds, Judge Center, Staff and Settings render inside the shell with their tab active" do
      tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
      round = tournament.rounds.create!(type: SwissRound, number: 1)
      JudgeCall.create!(event: tournament, reason: "rules")

      { organizer_tournament_event_participants_path(tournament, layout: "application") => "Roster",
        organizer_tournament_round_path(tournament, round) => "Rounds",
        organizer_tournament_judge_calls_path(tournament) => "Judge Center",
        organizer_tournament_staff_index_path(tournament) => "Staff",
        edit_organizer_tournament_path(tournament) => "Settings" }.each do |path, tab|
        get path

        assert_response :success, path
        assert_select "[data-tournament-hero] .co-title", text: tournament.name
        assert_tabs active: tab, open_calls: 1
        assert_no_legacy_classes
      end
      assert_select "[data-tabs] a[href=?]", organizer_tournament_round_path(tournament, round), text: "Rounds"
    end

    test "Settings is a full page with Event, Structure, Results, Registration, Standings and Danger zone" do
      tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                           state: :registration_open)

      get edit_organizer_tournament_path(tournament)

      assert_select "turbo-frame#modal form", 0
      assert_select "[data-settings] .form-section" do |sections|
        # The Road to Euro section (module road, on in tests) sits before Registration, with Judges between them.
        assert_equal(["Event", "Structure", "Results", "Road to the cEDH European Championship",
                      "Judges", "Registration & check-in", "Standings"],
                     sections.map { |section| section.text.strip })
      end
      assert_select "[data-danger-zone] button", text: "Cancel event"
      assert_select "[data-settings] .field input.field-input[name='tournament[name]']"
    end

    test "a scorekeeper sees only the tabs of their role" do
      tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
      user = User.create!(name: "Score", email_address: "score-#{SecureRandom.hex(3)}@example.com",
                          password: "password123")
      EventStaff.create!(event: tournament, user: user, role: "scorekeeper")
      sign_in(user)

      get organizer_tournament_path(tournament)

      assert_select "[data-tabs] .tab", 3
      assert_select "[data-tournament-hero] input[name='tournament[state]']", 0
      assert_select "[data-overview-export]", 1
    end

    test "a judge sees Overview, Roster, Rounds and Judge Center, and no Staff or Settings" do
      tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
      user = User.create!(name: "Judge", email_address: "judge-#{SecureRandom.hex(3)}@example.com",
                          password: "password123")
      EventStaff.create!(event: tournament, user: user, role: "judge")
      sign_in(user)

      get organizer_tournament_path(tournament)

      assert_select "[data-tabs] .tab", 4
      assert_select "[data-tabs] .tab", text: /Overview|Roster|Rounds|Judge Center/, count: 4
      assert_select "[data-tabs] .tab", text: /Staff|Settings/, count: 0
      assert_select "[data-overview-export]", 1
    end

    test "a tournament with no rounds shows the Rounds tab disabled" do
      tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                           state: :registration_open)

      get organizer_tournament_path(tournament)

      assert_select "[data-tabs] span.tab-off[aria-disabled=true]", text: "Rounds"
      assert_select "[data-tabs] a.tab", text: "Rounds", count: 0
    end

    test "a finished tournament's Rounds tab links to the last round" do
      tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
      tournament.rounds.create!(type: SwissRound, number: 1)
      later = tournament.rounds.create!(type: SwissRound, number: 2)
      tournament.update_columns(state: Tournament.states[:finished]) # rubocop:disable Rails/SkipsModelValidations

      get organizer_tournament_path(tournament)

      assert_select "[data-tabs] a[href=?]", organizer_tournament_round_path(tournament, later), text: "Rounds"
    end

    test "registration_closed with no swiss rounds offers single elimination in the banner" do
      tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer),
                                           state: :registration_closed, format: "one_v_one")
      tournament.update_columns(swiss_rounds_count: 0, top_cut_size: 4) # rubocop:disable Rails/SkipsModelValidations

      get organizer_tournament_path(tournament)

      assert_select "[data-tournament-hero] form input[name='tournament[state]'][value=single_elimination]"
      assert_select "[data-tournament-hero] input[name='tournament[state]'][value=swiss]", 0
    end

    private

    def assert_tabs(active:, open_calls:)
      assert_select "[data-tabs] .tab", 6
      assert_select "[data-tabs] .tab-on", 1
      assert_select "[data-tabs] .tab-on", text: /\A\s*#{active}/
      assert_select "[data-tabs] [data-judge-calls-count]", text: open_calls.to_s
    end

    def assert_no_legacy_classes
      assert_select "[class*=purple], [class*=orange-], [class*=bg-gray], [class*='dark:']", 0
    end

    def sign_in(user)
      post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
    end
  end
end
