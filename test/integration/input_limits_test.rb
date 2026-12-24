# frozen_string_literal: true

require "test_helper"

# Limits on what is typed and sent, and who may do what with it (pictures: PictureLimitsTest; the live connection:
# MessageLimitTest).
class InputLimitsTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
  include RateLimitStore
  include ActionMailer::TestHelper

  def sign_in(user, password: "password123")
    post session_path, params: { session: { email_address: user.email_address, password: password } }
  end

  test "whatever is typed at sign-in or in a password reset is kept short" do
    long = "x" * 100_000
    post session_path, params: { session: { email_address: long, password: "x" } }, as: :json
    post passwords_path, params: { email_address: long }

    rows = AuditEvent.where(action: %w[sign_in_failed password_reset_requested])
    assert_equal 2, rows.count
    assert_equal [User::EMAIL_MAX], rows.map { |row| row.data["email"].length }.uniq

    row = Audit.record(:sign_in_failed, email: long, count: 3)
    assert_equal [Audit::MAX_TEXT, 3], [row.reload.data["email"].length, row.data["count"]]
  end

  test "a name has a limit at sign-up and on the account; an older longer one keeps working" do
    form = { email_address: "long@example.com", password: "password123", password_confirmation: "password123" }
    assert_no_difference -> { User.count } do
      post registrations_path, params: { user: form.merge(name: "x" * 101) }
      post registrations_path, params: { user: form.merge(name: "x", email_address: "#{'x' * 250}@example.com") }
    end
    assert_response :unprocessable_entity
    assert_difference -> { User.count }, 1 do
      post registrations_path, params: { user: form.merge(name: "x" * 100) }
    end

    user = users(:player_one)
    user.update_columns(name: "y" * 300) # rubocop:disable Rails/SkipsModelValidations -- from before the limit
    assert user.reload.update(bio: "Still saves")
    assert_not user.update(name: "z" * 101)
  end

  test "a player added by hand with a very long name is added, the name cut" do
    participant = EventParticipant.create!(event: events(:medium_tournament), player_email: "new-one@example.com",
                                           player_name: "n" * 5000, accepted_terms: true)
    assert_equal User::NAME_MAX, participant.player.user.name.length

    guest = EventParticipant.create!(event: events(:medium_tournament), player_name: "g" * 5000, accepted_terms: true)
    assert_equal User::NAME_MAX, guest.player.guest_name.length
  end

  test "a sign-in keeps the start of the browser's name only" do
    user = users(:player_one)
    post session_path, params: { session: { email_address: user.email_address, password: "password123" } },
                       headers: { "User-Agent" => "x" * 50_000 }
    assert_equal 500, user.sessions.sole.user_agent.length

    delete session_path
    post session_path, params: { session: { email_address: user.email_address, password: "password123" } },
                       headers: { "User-Agent" => "#{'x' * 499}#{'é' * 50}".b }
    assert_equal "#{'x' * 499}é", user.sessions.sole.user_agent
  end

  test "the reasons typed in a league are kept short" do
    league = LeagueBuilder.build(players: 5, organizer: event_organizers(:standard_organizer))
    players = league.event_participants.order(:created_at).to_a
    LeagueBuilder.fill_table!(league, players.first(4))
    table = league.league_tables.sole
    Leagues::Tables::RequestCancel.call(table: table, participant: players.first, reason: "r" * 9000)
    assert_equal LeagueTable::REASON_MAX, table.reload.cancel_reason.length
  end

  test "a Moxfield link shared with a long tail is accepted, only the deck's address kept" do
    entry = EventParticipant.new(decklist: "https://moxfield.com/decks/AbC-1_2/?utm_source=x&fbclid=#{'z' * 900}")
    assert_equal "https://moxfield.com/decks/AbC-1_2", entry.decklist
    entry.valid?
    assert_empty entry.errors[:decklist]
    entry.decklist = "https://moxfield.com/decks/#{'a' * 5000}"
    entry.valid?
    assert_not_empty entry.errors[:decklist]
  end

  test "a cover refused by the tournament's form is explained on the form" do
    require "active_storage/vips"
    Tempfile.create(["poster", ".png"]) do |poster|
      Vips::Image.black(4961, 7016).pngsave(poster.path)
      sign_in(users(:organizer_user))
      patch organizer_tournament_path(events(:medium_tournament)),
            params: { tournament: { name: "Typed name", cover: Rack::Test::UploadedFile.new(poster.path, "image/png") } }
    end
    assert_response :unprocessable_entity
    assert_includes response.body, I18n.t("activerecord.errors.messages.too_many_pixels")
    assert_select "input[value='Typed name']"
  end

  test "starting a league table's clock again answers the same and reloads nobody" do
    league = LeagueBuilder.build(players: 5, organizer: event_organizers(:standard_organizer))
    players = league.event_participants.order(:created_at).to_a
    user = User.create!(name: players.first.name, email_address: "clock@example.com", password: "password123")
    players.first.update!(player: user.player)
    LeagueBuilder.fill_table!(league, players.first(4))
    sign_in(user)
    table = league.league_tables.sole
    2.times do |time|
      clear_enqueued_jobs
      post clock_league_table_path(league, table)
      assert_response :redirect
      assert_equal(time.zero?, enqueued_jobs.any? { |job| job["job_class"].include?("Broadcast") })
    end
    assert_not_nil table.pod.reload.clock_started_at
  end

  test "the two confirmation mails carry nothing the sender typed" do
    user = User.new(name: "Win a prize at evil.example", email_address: "stranger@example.com",
                    password: "password123", needs_confirmation: true)
    user.save!
    user.update!(unconfirmed_email: "other@example.com")

    I18n.available_locales.each do |locale|
      I18n.with_locale(locale) do
        [ConfirmationsMailer.confirm(user), ConfirmationsMailer.change(user)].each do |mail|
          bodies = [mail.html_part, mail.text_part].map { |part| part.body.decoded }
          assert_no_match(/evil|prize|translation missing|%\{/i, bodies.join)
        end
      end
    end
  end

  test "a password reset drops an e-mail change still waiting, so its old link does nothing" do
    user = users(:player_one)
    user.update!(unconfirmed_email: "thief@example.com")
    link = confirmation_path(user.generate_token_for(:email_change))

    patch password_path(user.password_reset_token),
          params: { password: "brand-new-1", password_confirmation: "brand-new-1" }
    assert_nil user.reload.unconfirmed_email
    get link
    assert_redirected_to new_confirmation_path
    assert_equal "player1@example.com", user.reload.email_address
    assert_empty user.sessions
  end

  test "a new password and a new e-mail asked for together both count" do
    user = users(:player_one)
    sign_in(user)
    patch account_path, params: { user: { email_address: "next@example.com", current_password: "password123",
                                          password: "brand-new-1", password_confirmation: "brand-new-1" } }
    assert_equal "next@example.com", user.reload.unconfirmed_email
    assert user.authenticate("brand-new-1")

    assert_enqueued_emails 1 do
      patch account_path, params: { user: { email_address: "next@example.com", current_password: "brand-new-1",
                                            password: "brand-new-2", password_confirmation: "brand-new-2" } }
    end
    assert_equal "next@example.com", user.reload.unconfirmed_email, "the same address asked for again"
    patch account_path, params: { user: { current_password: "brand-new-2", password: "brand-new-3",
                                          password_confirmation: "brand-new-3" } }
    assert_nil user.reload.unconfirmed_email
  end

  test "blocking an account drops its waiting e-mail change" do
    user = users(:player_one)
    user.update!(unconfirmed_email: "thief@example.com")
    users(:organizer_user).update!(admin: true)
    sign_in(users(:organizer_user))
    patch block_admin_account_path(user)
    assert_predicate user.reload, :blocked?
    assert_nil user.unconfirmed_email
  end

  test "a request to organize is approved only once the account's e-mail is confirmed" do
    account = User.create!(name: "Shop", email_address: "shop@example.com", password: "password123",
                           needs_confirmation: true)
    signup = WaitlistSignup.create!(name: "Shop", email: "shop@example.com")
    users(:organizer_user).update!(admin: true)
    sign_in(users(:organizer_user))

    get admin_organizers_path
    assert_select "tr[data-signup='#{signup.id}'] [data-account]", text: I18n.t("admin.organizers.unconfirmed")
    assert_select "tr[data-signup='#{signup.id}'] button", text: I18n.t("admin.organizers.approve"), count: 0
    patch approve_admin_organizer_path(signup)
    assert_equal I18n.t("admin.organizers.unconfirmed_alert"), flash[:alert]
    assert_nil signup.reload.approved_at

    account.confirm!
    patch approve_admin_organizer_path(signup)
    assert_not_nil signup.reload.approved_at
    assert_predicate account.reload.event_organizer, :present?
  end

  test "a bio is text: no link, picture or style of its own; its lines stay" do
    user = users(:player_one)
    user.update!(bio: %(First <a href="https://evil.example" class="fixed inset-0">Sign in</a>\nsecond & third\n\n) +
                      %(<img src="https://evil.example/x.png">))
    get profile_path(user.handle)

    assert_response :success
    assert_select "[data-profile-bio] a, [data-profile-bio] img", 0
    assert_select "[data-profile-bio] p", 2
    assert_select "[data-profile-bio] br", 1
    assert_select "[data-profile-bio]", text: %r{<a href="https://evil\.example" class="fixed inset-0">Sign in</a>}
    assert_select "[data-profile-bio]", text: /second & third/
  end

  test "a circuit's and an organizer's descriptions are text too" do
    organizer = event_organizers(:standard_organizer)
    text = %(Lisbon <a href="https://evil.example">cup</a>)
    organizer.update!(description: text)
    circuit = Circuit.create!(name: "Text", description: text, event_organizer: organizer)

    get circuit_path(circuit)
    assert_select "[data-circuit-description]", text: /<a href=/
    assert_select "[data-circuit-description] a", 0
    get organizer_profile_path(organizer.user.handle)
    assert_select "[data-organizer-description]", text: /<a href=/
    assert_select "[data-organizer-description] a", 0
  end

  test "a judge cannot cancel the tournament, by name or number; the organizer can" do
    tournament = events(:medium_tournament)
    judge = users(:player_nine)
    EventStaff.create!(event: tournament, user: judge, role: "judge")
    sign_in(judge)
    ["canceled", Tournament.states.fetch("canceled")].each do |state|
      patch organizer_tournament_path(tournament), params: { tournament: { state: state } }, as: :json
      assert_equal I18n.t("flash.alert.not_allowed"), flash[:alert]
      assert_equal "registration_open", tournament.reload.state
    end
    patch organizer_tournament_path(tournament), params: { tournament: { state: "registration_closed" } }
    assert_equal "registration_closed", tournament.reload.state

    sign_in(users(:organizer_user))
    patch organizer_tournament_path(tournament), params: { tournament: { state: "canceled" } }
    assert_equal "canceled", tournament.reload.state
  end

  test "someone guessing from one address does not close the sign-in for the account's owner" do
    with_memory_rate_limit_store do
      guess =
        lambda do |ip, password|
          post session_path, params: { session: { email_address: "player1@example.com", password: password } },
                             env: { "REMOTE_ADDR" => ip }
        end
      150.times { guess.call("10.0.0.1", "wrong") }
      assert_equal I18n.t("flash.alert.try_again_later"), flash[:alert]
      guess.call("10.0.0.2", "password123")
      assert_equal I18n.t("flash.notice.signed_in"), flash[:notice]
    end
  end

  test "a list in place of the e-mail counts as one address and sends no mail" do
    with_memory_rate_limit_store do
      assert_no_enqueued_emails do
        6.times { post passwords_path, params: { email_address: ["player1@example.com"] } }
      end
      assert_equal I18n.t("flash.alert.try_again_later"), flash[:alert]
    end
  end

  test "bad addresses are answered as such and leave no error behind" do
    recorder = ErrorRecorder.new
    Rails.error.subscribe(recorder)
    assert_no_difference -> { ErrorEvent.count } do
      { "/auth/nothing/callback" => 404, "/events?q=a%00b" => 400, "/t/a%00b" => 400, "/leagues/a%00b" => 400,
        "/api/v1/events/a%00/standings" => 400, "/events?x[a][]=%00" => 400,
        "/events?page[]=1" => 200, "/events?page[a]=1" => 200, "/?locale[a]=x" => 200, "/?locale[]=x" => 200,
        "/t/#{events(:small_tournament_swiss).slug}/standings?page=99999999999999999999999" => 200,
        "/events?past=1&page=99999999999999999999999" => 200, "/events?page=abc" => 200,
        "/events?page=" => 200 }.each do |path, status|
        get path
        assert_response status, path
      end
      post session_path, params: { session: { email_address: "a\0b", password: "x" } }
      assert_response :bad_request
    end
  ensure
    Rails.error.unsubscribe(recorder)
  end

  test "the same error is kept 50 times an hour at most" do
    error = RuntimeError.new("again")
    recorder = ErrorRecorder.new
    60.times { recorder.report(error, handled: false, severity: :error, context: {}) }
    assert_equal 50, ErrorEvent.where(message: "again").count
    travel 61.minutes do
      recorder.report(error, handled: false, severity: :error, context: {})
    end
    assert_equal 51, ErrorEvent.where(message: "again").count
  end

  test "the standings' column headers never lead to another site" do
    tournament = events(:small_tournament_swiss)
    %w[host=evil.example script_name=//evil.example protocol=javascript only_path=false].each do |extra|
      get "/t/#{tournament.slug}/standings?q=pla&locale=pt&#{extra}"
      assert_response :success
      links = css_select("a[data-standings-sort]").pluck("href")
      assert_operator links.size, :>, 2
      links.each do |link|
        assert_match(%r{\A/t/#{tournament.slug}/standings\?}, link)
        assert_includes link, "q=pla"
        assert_includes link, "locale=pt"
      end
    end
  end

  test "opening and closing league tables without stopping is refused" do
    league = LeagueBuilder.build(players: 5, organizer: event_organizers(:standard_organizer))
    participant = league.event_participants.order(:created_at).first
    participant.update!(player: users(:player_nine).player || Player.create!(user: users(:player_nine), key: "nine"))
    sign_in(users(:player_nine).reload)
    with_memory_rate_limit_store do
      15.times do
        post league_tables_path(league)
        post close_league_table_path(league, league.league_tables.reload.order(:created_at).last)
      end
      assert_no_difference -> { league.league_tables.count } do
        post league_tables_path(league)
      end
      assert_equal I18n.t("flash.alert.try_again_later"), flash[:alert]
      assert_redirected_to league_path(league)
    end
  end

  test "the public feeds leave out a suspended organizer's unfinished events, and keep the finished ones" do
    organizer = event_organizers(:standard_organizer)
    tournament = events(:small_tournament_swiss)
    league = LeagueBuilder.build(players: 5, organizer: organizer)
    feeds = %w[standings rounds info].map { |feed| "/api/v1/events/#{tournament.slug}/#{feed}" }
    feeds << "/api/v1/leagues/#{league.slug}/live"
    check = ->(status) { feeds.each { |path| get(path) && assert_response(status, path) } }

    check.call(:success)
    organizer.update!(suspended_at: Time.current)
    check.call(:not_found)
    [tournament, league].each { |event| event.update_columns(state: event.class.states.fetch("finished")) } # rubocop:disable Rails/SkipsModelValidations
    check.call(:success)
  end
end
