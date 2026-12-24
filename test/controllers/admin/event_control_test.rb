# frozen_string_literal: true

require "test_helper"

module Admin
  # /admin/events/:id: a site admin corrects, cancels and puts back any organizer's event (owner, 2026-12-22).
  class EventControlTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
    KINDS = %w[event_closed event_reopened event_restored event_corrected].freeze

    setup do
      @organizer = event_organizers(:standard_organizer)
      @event = TournamentBuilder.build(players: 4, organizer: @organizer, state: :registration_open)
      @admin = users(:admin_user)
      sign_in_as(@admin)
    end

    def sign_in_as(user)
      post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
    end

    # Eight players, round 1 closed and round 2 not published, then finished by the admin.
    def early_finish(**settings)
      event = TournamentBuilder.build(players: 8, organizer: @organizer)
      event.update_columns(settings) if settings.any? # rubocop:disable Rails/SkipsModelValidations
      event.rounds.create!(type: SwissRound, number: 1)
      TournamentBuilder.play_round!(event, winners: { 1 => 0, 2 => 0 })
      event.rounds.create!(type: SwissRound, number: 2) if event.rounds.count == 1
      patch step_admin_event_path(event, step: "close")
      event.reload
    end

    def league_in_cut
      league = LeagueBuilder.build(players: 4, organizer: @organizer, min_games_for_cut: 1, top_cut_size: 4)
      report(LeagueBuilder.fill_table!(league, league.event_participants.to_a))
      Leagues::Lifecycle.close(league, by: nil)
      Leagues::Lifecycle.make_cut(league.reload, by: nil)
      league.reload
    end

    # The first of the table wins; returns them.
    def report(pod)
      pod.event_participants.first.tap { |winner| Results::Apply.call(pod: pod, type: "Win", winner: winner) }
    end

    def told(kind) = Notification.where(kind: kind, subject: @event).pluck(:user_id).sort

    def player_ids = @event.event_participants.reload.map { |entry| entry.player.user_id }.sort

    test "nobody else reaches it" do
      delete session_path
      sign_in_as(users(:organizer_user))

      get admin_event_path(@event)
      assert_response :not_found
      patch admin_event_path(@event), params: { event: { country: "PT" } }
      assert_response :not_found
      patch step_admin_event_path(@event, step: "cancel")
      assert_response :not_found
      patch step_admin_event_path(@event, step: "restore")
      assert_response :not_found
      assert @event.reload.registration_open?
    end

    test "an event a computer is running without internet: said before the buttons, and held no more once it is over" do
      %w[close cancel].each do |step|
        event = TournamentBuilder.build(players: 8, organizer: @organizer)
        event.rounds.create!(type: SwissRound, number: 1)
        TournamentBuilder.play_round!(event, winners: { 1 => 0, 2 => 0 })
        get admin_event_path(event)
        assert_select "[data-no-internet-held]", count: 0
        hold = NoInternet::Hold.take(event, by: @organizer.user, laptop: SecureRandom.uuid)
        get admin_event_path(event)
        assert_select "[data-no-internet-held]", text: I18n.t("no_internet.held.admin")
        patch step_admin_event_path(event, step: step)

        assert_not_predicate event.reload, :no_internet_held?, step
        hold.reload
        assert_equal ["event_over", @admin], [hold.release_reason, hold.released_by]
        assert_equal @admin, AuditEvent.find_by!(action: "emergency_hold_taken_back", event: event).actor_user
      end
    end

    test "the list leads to the event's page, a league too" do
      league = LeagueBuilder.build(players: 2, organizer: @organizer)
      get admin_events_path

      [@event, league].each do |event|
        assert_select "tr[data-event='#{event.id}'] a[href='#{admin_event_path(event)}']", text: event.name
        get admin_event_path(event)
        assert_response :success
        assert_select "[data-admin-event]", text: /#{Regexp.escape(@organizer.user.email_address)}/
        get admin_events_path
      end
    end

    test "a country saved wrong is corrected, audited, and the organizer hears of it" do
      @event.update_columns(country: "PO") # rubocop:disable Rails/SkipsModelValidations

      get admin_event_path(@event)
      assert_select "select[name='event[country]'] option[value=PT]"

      patch admin_event_path(@event), params: { event: { country: "PT" } }

      assert_redirected_to admin_event_path(@event)
      assert_equal "PT", @event.reload.country
      audit = AuditEvent.where(action: "event_corrected").sole
      assert_equal [@admin, @event.id, { "country" => "PO → PT" }], [audit.actor_user, audit.event_id, audit.data]
      assert_equal [@organizer.user_id], told("event_corrected")
    end

    test "nothing changed says nothing; a wrong value is refused with its reason" do
      patch admin_event_path(@event), params: { event: { name: @event.name } }
      assert_empty told("event_corrected")
      assert_not AuditEvent.exists?(action: "event_corrected")

      patch admin_event_path(@event), params: { event: { name: "", country: "XX" } }
      assert_response :unprocessable_entity
      assert_select "[role=alert] li", minimum: 2
      assert_equal @event.name, @event.reload.name
    end

    test "only the page's own fields are taken" do
      patch admin_event_path(@event),
            params: { event: { address: "Rua A, Lisboa", unlisted: "1", state: "finished", tier: "gold", slug: "x-y",
                               event_organizer_id: event_organizers(:standard_organizer).id } }

      @event.reload
      assert_equal ["Rua A, Lisboa", true, "registration_open", "none"],
                   [@event.address, @event.unlisted, @event.state, @event.tier]
      assert_not_equal "x-y", @event.slug
    end

    test "cancel hides it, tells the organizer and the players, and is audited" do
      patch step_admin_event_path(@event, step: "cancel"), params: { tell_players: "1" }

      assert_redirected_to admin_event_path(@event)
      assert @event.reload.canceled?
      assert_equal [*player_ids, @organizer.user_id].sort, told("event_canceled")
      audit = AuditEvent.where(action: "event_state_changed", event: @event).sole
      assert_equal({ "from" => "registration_open", "to" => "canceled", "by_admin" => true }, audit.data)

      get play_event_path(@event.slug)
      assert_response :not_found
    end

    test "without the tick only the organizer hears; a player who dropped never does" do
      gone = @event.event_participants.first
      gone.update!(dropped: true)
      patch step_admin_event_path(@event, step: "cancel")
      assert_equal [@organizer.user_id], told("event_canceled")

      patch step_admin_event_path(@event, step: "restore")
      patch step_admin_event_path(@event, step: "cancel"), params: { tell_players: "1" }
      assert_not_includes told("event_canceled"), gone.player.user_id
    end

    test "an event with an old invalid field can still be canceled" do
      @event.update_columns(top_cut_size: 999, country: "PO") # rubocop:disable Rails/SkipsModelValidations

      patch step_admin_event_path(@event, step: "cancel")
      assert @event.reload.canceled?
    end

    test "put back returns to the state it had and tells whoever heard of the cancel" do
      @event.update_columns(state: Tournament.states.fetch("registration_closed")) # rubocop:disable Rails/SkipsModelValidations
      patch step_admin_event_path(@event, step: "cancel"), params: { tell_players: "1" }
      get admin_event_path(@event)
      assert_equal %w[restore], css_select("[data-admin-step]").pluck("data-admin-step")

      patch step_admin_event_path(@event, step: "restore")

      assert @event.reload.registration_closed?
      assert_equal [*player_ids, @organizer.user_id].sort, told("event_restored")
      assert_empty told("event_canceled")
      assert_equal({ "from" => "canceled", "to" => "registration_closed", "by_admin" => true },
                   AuditEvent.where(action: "event_state_changed", event: @event).recent.first.data)
    end

    test "one with no record of its state comes back with registration closed" do
      @event.update_columns(state: Tournament.states.fetch("canceled")) # rubocop:disable Rails/SkipsModelValidations
      patch step_admin_event_path(@event, step: "restore")

      assert @event.reload.registration_closed?
      assert_equal [@organizer.user_id], told("event_restored")
    end

    test "a finished event or a draft is never canceled, and only a canceled one is put back" do
      %w[finished draft].each do |state|
        @event.update_columns(state: Tournament.states.fetch(state)) # rubocop:disable Rails/SkipsModelValidations
        patch step_admin_event_path(@event, step: "cancel")
        assert_equal I18n.t("admin.events.manage.not_now"), flash[:alert]
        patch step_admin_event_path(@event, step: "restore")
        assert_equal I18n.t("admin.events.manage.not_now"), flash[:alert]
        assert_equal state, @event.reload.state
      end
      assert_empty told("event_canceled")
    end

    test "a league in play is canceled and put back" do
      league = LeagueBuilder.build(players: 4, organizer: @organizer)
      patch step_admin_event_path(league, step: "cancel")
      assert league.reload.canceled?
      patch step_admin_event_path(league, step: "restore")
      assert league.reload.play?
    end

    test "an unknown step is not found" do
      patch step_admin_event_path(@event, step: "delete")
      assert_response :not_found
    end

    test "closing registration keeps the event on the site, and it opens again" do
      patch step_admin_event_path(@event, step: "close")
      assert @event.reload.registration_closed?
      assert_equal [@organizer.user_id], told("event_closed")
      get play_event_path(@event.slug)
      assert_response :success

      patch step_admin_event_path(@event, step: "reopen")
      assert @event.reload.registration_open?
      assert_equal [@organizer.user_id], told("event_reopened")
    end

    test "a tournament with no round played is only canceled" do
      event = TournamentBuilder.build(players: 8, organizer: @organizer)
      event.rounds.create!(type: SwissRound, number: 1, published: true, started_at: Time.current)

      get admin_event_path(event)
      assert_equal %w[cancel], css_select("[data-admin-step]").pluck("data-admin-step")
      patch step_admin_event_path(event, step: "close")
      assert event.reload.swiss?
    end

    test "finishing a running tournament removes a round without all its results, and says so first" do
      event = TournamentBuilder.build(players: 8, organizer: @organizer)
      event.rounds.create!(type: SwissRound, number: 1)
      TournamentBuilder.play_round!(event, winners: { 1 => 0, 2 => 0 })
      second = event.rounds.create!(type: SwissRound, number: 2, published: true, started_at: Time.current)
      report(second.pods.find_by!(number: 1))
      get admin_event_path(event, locale: :en)
      assert_select "[data-lost-round]", /Round 2 is not complete .*1 of 2 tables/
      assert_select "[data-admin-step=close][data-turbo-confirm*='Round 2 is not complete']"

      patch step_admin_event_path(event, step: "close")
      assert event.reload.finished?
      assert_equal [1], event.rounds.pluck(:number)
      assert_equal (1..8).to_a, event.event_participants.pluck(:final_position).sort
      assert AuditEvent.exists?(action: "round_undone", event_id: event.id)
    end

    test "the warning also shows when the only result is contested" do
      event = TournamentBuilder.build(players: 4, organizer: @organizer)
      event.rounds.create!(type: SwissRound, number: 1)
      TournamentBuilder.play_round!(event, winners: { 1 => 0 })
      second = event.rounds.create!(type: SwissRound, number: 2, published: true, started_at: Time.current)
      report(second.pods.sole)
      second.pods.sole.update!(disputed: true)

      get admin_event_path(event, locale: :en)
      assert_select "[data-lost-round]", /0 of 1 tables/
    end

    test "finishing a running tournament closes a complete round, and reopening gives it back" do
      event = TournamentBuilder.build(players: 8, organizer: @organizer)
      round = event.rounds.create!(type: SwissRound, number: 1, published: true, started_at: Time.current)
      report(round.pods.find_by!(number: 1))
      assert_nil Events::Control.closing(event.reload)
      report(round.pods.find_by!(number: 2))
      call = event.judge_calls.create!(pod: round.pods.find_by!(number: 2), reason: "Regra")
      get admin_event_path(event)
      assert_select "[data-lost-round]", 0
      patch step_admin_event_path(event, step: "close")

      assert event.reload.finished?
      assert round.reload.past?
      assert_equal 1, event.rounds.count
      assert_equal "unanswered", call.reload.status
      assert_equal 8, StandingsSnapshot.where(event_id: event.id, round_number: 1).count

      patch step_admin_event_path(event, step: "reopen")
      assert event.reload.swiss?
      assert_not round.reload.past?
      assert_equal 8, round.results.count
      assert_equal [nil], event.event_participants.pluck(:final_position).uniq
    end

    test "a cut finished before its final has no finalists on the Metagame" do
      event = TournamentBuilder.build(players: 16, organizer: @organizer)
      event.update_columns(state: Tournament.states.fetch("single_elimination"), # rubocop:disable Rails/SkipsModelValidations
                           swiss_rounds_count: 1, top_cut_size: 16)
      event.rounds.create!(type: SwissRound, number: 1)
      TournamentBuilder.play_round!(event, winners: { 1 => 0, 2 => 0, 3 => 0, 4 => 0 })
      cut = event.rounds.create!(type: SingleEliminationRound, number: 2, published: true, started_at: Time.current)
      cut.pods.each { |pod| report(pod) }
      patch step_admin_event_path(event, step: "close")

      assert event.reload.finished?
      assert cut.reload.past?
      assert_not cut.last_single_elimination_round?
      assert_empty Metagame.new(event).finalists
    end

    test "a round left open on a page and closed again starts no other round" do
      event = early_finish
      round = event.rounds.sole
      delete session_path
      sign_in_as(@organizer.user)
      patch organizer_tournament_round_path(event, round), params: { round: { action: :close } }

      assert_redirected_to organizer_tournament_round_path(event, round)
      assert_equal 1, event.rounds.reload.count
    end

    test "a league: closed, reopened, closed and finished; a cut under way is finished too" do
      league = LeagueBuilder.build(players: 4, organizer: @organizer)
      { "close" => "closed", "reopen" => "play" }.each do |step, state|
        patch step_admin_event_path(league, step: step)
        assert_equal state, league.reload.state, "after #{step}: #{flash[:alert]}"
      end
      2.times { patch step_admin_event_path(league, step: "close") }
      assert league.reload.finished?

      other = LeagueBuilder.build(players: 4, organizer: @organizer, state: :finals)
      patch step_admin_event_path(other, step: "close")
      assert other.reload.finished?
    end

    test "a tournament finished early: the next round not started is undone, and reopening takes the early end back" do
      event = early_finish(road_ticket_count: 1)
      assert_equal [1], event.rounds.pluck(:number)
      assert Post.exists?(event: event, kind: "result")
      assert event.reload.road_due_at
      assert Notification.exists?(kind: "road_tickets_due", subject: event)

      patch step_admin_event_path(event, step: "reopen")
      assert_not Post.exists?(event: event, kind: "result")
      assert_not Notification.exists?(kind: "road_tickets_due", subject: event)
      assert_nil event.reload.road_due_at
    end

    test "finished before its cut and reopened: the winner on the feed waits for the cut" do
      event = TournamentBuilder.build(players: 8, organizer: @organizer)
      event.update_columns(swiss_rounds_count: 1, top_cut_size: 4) # rubocop:disable Rails/SkipsModelValidations
      event.rounds.create!(type: SwissRound, number: 1)
      TournamentBuilder.play_round!(event, winners: { 1 => 0, 2 => 0 })
      patch step_admin_event_path(event, step: "close")
      assert Post.exists?(event: event, kind: "result")

      patch step_admin_event_path(event, step: "reopen")
      assert_not Post.exists?(event: event, kind: "result")
    end

    test "finishing and reopening a tournament refreshes the pages open on it" do
      event = TournamentBuilder.build(players: 8, organizer: @organizer)
      event.rounds.create!(type: SwissRound, number: 1)
      TournamentBuilder.play_round!(event, winners: { 1 => 0, 2 => 0 })

      %w[close reopen].each do |step|
        assert_enqueued_with(job: Live::BroadcastRoundJob) { patch step_admin_event_path(event, step: step) }
      end
    end

    test "a league finished in its cut: a complete round is closed, one without its winners is removed" do
      [false, true].each do |played|
        league = league_in_cut
        winner = report(LeagueCutRound.find_by!(event: league).pods.sole) if played
        patch step_admin_event_path(league, step: "close")

        assert league.reload.finished?
        assert_equal (played ? 1 : 0), league.rounds.finished.where(type: "LeagueCutRound").count
        assert_not league.rounds.exists?(finished_at: nil)
        assert_equal 1, winner.reload.final_position if played
      end
    end

    test "a league with an old setting no longer valid is closed, reopened and finished" do
      league = LeagueBuilder.build(players: 4, organizer: @organizer)
      league.update_columns(online: true, registration_mode: "discord", discord_invite_url: nil) # rubocop:disable Rails/SkipsModelValidations
      assert_not league.reload.valid?

      { "close" => "closed", "reopen" => "play", "cancel" => "canceled", "restore" => "play" }.each do |step, state|
        patch step_admin_event_path(league, step: step)
        assert_equal state, league.reload.state, "after #{step}: #{flash[:alert]}"
      end
    end

    test "a league canceled while closing comes back closed when its last table was settled meanwhile" do
      league = LeagueBuilder.build(players: 4, organizer: @organizer, state: :closing)
      patch step_admin_event_path(league, step: "cancel")
      assert league.reload.canceled?
      patch step_admin_event_path(league, step: "restore")
      assert league.reload.closed?
    end

    test "a closed league with a correction waiting is not finished" do
      league = LeagueBuilder.build(players: 4, organizer: @organizer)
      LeagueBuilder.fill_table!(league, league.event_participants.to_a)
      league.update_columns(state: League.states.fetch("closed")) # rubocop:disable Rails/SkipsModelValidations
      assert_equal "league_final", Events::Control.closing(league.reload)
      league.league_tables.sole.update_columns(correction_state: "pending") # rubocop:disable Rails/SkipsModelValidations
      assert_nil Events::Control.closing(league.reload)
    end

    test "put back while the organizer is suspended: the players keep the notice of the cancel" do
      patch step_admin_event_path(@event, step: "cancel"), params: { tell_players: "1" }
      told = told("event_canceled")
      @organizer.update_columns(suspended_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
      patch step_admin_event_path(@event, step: "restore")

      assert_equal told - [@organizer.user_id], told("event_canceled")
      assert_equal [@organizer.user_id], told("event_restored")
      delete session_path
      sign_in_as(@organizer.user)
      get notifications_path
      assert_select "a[href='#{play_event_path(@event.slug)}']", 0
    end

    test "a second cancel without the players says nothing to them when it is put back" do
      patch step_admin_event_path(@event, step: "cancel"), params: { tell_players: "1" }
      patch step_admin_event_path(@event, step: "restore")
      patch step_admin_event_path(@event, step: "cancel")
      assert_empty told("event_restored")
      patch step_admin_event_path(@event, step: "restore")
      assert_equal [@organizer.user_id], told("event_restored")
    end

    test "with no record left, its rounds say where it was" do
      event = TournamentBuilder.build(players: 8, organizer: @organizer)
      event.rounds.create!(type: SwissRound, number: 1, published: true)
      event.update_columns(state: Tournament.states.fetch("canceled")) # rubocop:disable Rails/SkipsModelValidations
      patch step_admin_event_path(event, step: "restore")
      assert event.reload.swiss?

      league = LeagueBuilder.build(players: 4, organizer: @organizer)
      LeagueBuilder.fill_table!(league, league.event_participants.to_a)
      league.update_columns(state: League.states.fetch("canceled")) # rubocop:disable Rails/SkipsModelValidations
      patch step_admin_event_path(league, step: "restore")
      assert league.reload.play?
    end

    test "a place freed while it was canceled goes to the waiting list" do
      @event.update!(maximum_participants: 4, waitlist_enabled: true)
      waiting = @event.event_participants.create!(player_name: "Fila", player_email: "fila@example.com",
                                                  accepted_terms: true, waitlisted: true, waitlist_position: 1)
      patch step_admin_event_path(@event, step: "cancel")
      Registrations::Drop.call(participant: @event.event_participants.enrolled.first, by: @organizer.user,
                               reason: "drop")
      assert waiting.reload.waitlisted?

      patch step_admin_event_path(@event, step: "restore")
      assert_not waiting.reload.waitlisted?
    end

    test "leaving a canceled league keeps the player and their games" do
      league = LeagueBuilder.build(players: 5, organizer: @organizer)
      players = league.event_participants.order(:created_at).to_a
      report(LeagueBuilder.fill_table!(league, players.first(4)))
      patch step_admin_event_path(league, step: "cancel")

      Leagues::Leave.call(league: league.reload, participant: players.first, by: @organizer.user)

      assert players.first.reload.dropped?
      assert_equal 1, league.league_tables.count
    end

    test "a setting no longer valid does not stop a correction, and an untouched form says nothing" do
      @event.update_columns(state: Tournament.states.fetch("registration_closed"), top_cut_size: 16, address: nil, # rubocop:disable Rails/SkipsModelValidations
                            start_time: Time.zone.local(2026, 12, 30, 10, 15, 37))
      page = { name: @event.name, address: "", start_time: "2026-12-30T10:15", country: @event.country.to_s,
               end_time: @event.reload.end_time.strftime("%Y-%m-%dT%H:%M"), date_tba: "0", unlisted: "0" }

      patch admin_event_path(@event), params: { event: page }
      assert_redirected_to admin_event_path(@event)
      assert_not AuditEvent.exists?(action: "event_corrected")

      patch admin_event_path(@event), params: { event: page.merge(country: "ES") }
      assert_equal "ES", @event.reload.country
      assert_equal ["country"], AuditEvent.where(action: "event_corrected").sole.data.keys
    end

    test "the bell's lines, in the three languages" do
      %w[close reopen cancel restore].each { |step| patch step_admin_event_path(@event, step: step) }
      patch admin_event_path(@event), params: { event: { name: "Novo nome" } }
      delete session_path
      sign_in_as(@organizer.user)

      %w[en pt es].each do |locale|
        get notifications_path(locale: locale)
        assert_response :success
        KINDS.each do |kind|
          assert_includes response.body, I18n.t("notifications.kinds.#{kind}", event: "Novo nome", locale: locale)
        end
      end
    end
  end
end
