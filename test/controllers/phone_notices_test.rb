# frozen_string_literal: true

require "test_helper"

# Phone notices on the account and what ends them (2026-12-22).
class PhoneNoticesTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength -- one test per way out
  include PushDevices
  include RateLimitStore

  IPHONE = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_1 like Mac OS X) AppleWebKit/605.1.15 Mobile/15E148"

  setup do
    ENV["VAPID_PRIVATE_KEY"] = VAPID
    @user = users(:player_one)
    @user.update!(password: "password123")
  end

  teardown { ENV.delete("VAPID_PRIVATE_KEY") }

  def sign_in(user = @user)
    user.update!(password: "password123")
    post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
  end

  def turn_on(endpoint: push_address, **query)
    post phone_notices_path(**query), headers: { "User-Agent" => IPHONE },
                                      params: { push_subscription: { endpoint: endpoint, p256dh: P256DH, auth: AUTH } }
  end

  test "turning on keeps the device and its language, and the card says so" do
    sign_in
    turn_on(locale: "pt")
    row = @user.push_subscriptions.sole
    assert_equal %w[iPhone pt], [row.device, row.locale]
    assert_redirected_to account_path(locale: "pt", section: "phone")
    assert_equal "Avisos ligados neste dispositivo.", flash[:bell_notice]

    get account_path(locale: "pt", section: "phone")
    assert_select "[data-account-phone-notices][data-phone-notices-on-value=true]" do
      assert_select "label.switch-row input.switch[checked]", 1
      assert_select "form[action*=?] [name=_method][value=delete]", phone_notice_path(row)
    end
    get account_path(locale: "es")
    assert_equal "es", row.reload.locale
    get notifications_path
    assert_select "[data-phone-notices-link]", count: 0
  end

  test "turning on again with a new address replaces the old one" do
    sign_in
    2.times { turn_on }
    assert_equal 1, @user.push_subscriptions.count
  end

  test "a visitor signs in first; an address that is no push service's is refused" do
    turn_on
    assert_redirected_to new_session_path
    sign_in
    turn_on(endpoint: "https://127.0.0.1/x")
    assert_equal "This browser's notice service is not supported.", flash[:alert]
    assert_empty @user.push_subscriptions
  end

  test "one's other devices are listed and removed; someone else's is not found" do
    other = push_device_of(@user)
    theirs = push_device_of(users(:player_two))
    sign_in
    turn_on
    get account_path(section: "phone")
    assert_select "[data-phone-notices-others] li", count: 1
    delete phone_notice_path(other)
    assert_equal 1, @user.push_subscriptions.count
    delete phone_notice_path(theirs)
    assert_response :not_found
    delete phone_notice_path(@user.push_subscriptions.sole)
    assert_empty @user.push_subscriptions.reload
  end

  test "signing out ends them on this phone only; an ended session does not" do
    elsewhere = push_device_of(@user)
    sign_in
    turn_on
    @user.sessions.destroy_all
    get account_path
    assert_equal 2, @user.push_subscriptions.count, "the session ended by itself"
    sign_in
    delete session_path
    assert_equal [elsewhere], @user.push_subscriptions.reload.to_a
  end

  test "another person signing in on the phone ends the first one's there" do
    sign_in
    turn_on
    @user.sessions.destroy_all
    sign_in(users(:player_two))
    assert_empty @user.push_subscriptions.reload
  end

  test "a new password ends them everywhere else, a reset, a block and a deleted account everywhere" do
    push_device_of(@user)
    sign_in
    turn_on
    patch account_path, params: { user: { password: "another-pass1", password_confirmation: "another-pass1",
                                          current_password: "password123" } }
    assert_equal ["iPhone"], @user.push_subscriptions.reload.map(&:device)

    patch password_path(@user.reload.password_reset_token),
          params: { password: "another-pass2", password_confirmation: "another-pass2" }
    assert_empty @user.push_subscriptions.reload

    push_device_of(@user)
    Accounts::Anonymize.call(user: @user)
    assert_empty @user.push_subscriptions.reload
    push_device_of(users(:player_two))
    sign_in(users(:admin_user))
    patch block_admin_account_path(users(:player_two))
    assert_empty users(:player_two).push_subscriptions.reload
  end

  test "swapping two seats of a round already out tells both players again" do
    event = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer), state: :swiss)
    round = event.rounds.create!(type: SwissRound, number: 1)
    round.update!(published: true)
    one, two = round.pods.order(:number).map { |pod| pod.seatings.first }
    sign_in(users(:organizer_user))
    swap =
      lambda do
        patch swap_organizer_tournament_round_seatings_path(event, round),
              params: { player: one.reload.event_participant_id, pod: one.pod_id,
                        with_player: two.reload.event_participant_id, with_pod: two.pod_id }
      end
    assert_enqueued_jobs(1, only: Notifications::PushJob, &swap)
    round.update_columns(finished_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
    assert_no_enqueued_jobs(only: Notifications::PushJob, &swap)
  end

  test "twenty tries in ten minutes" do
    sign_in
    with_memory_rate_limit_store do
      21.times { turn_on(endpoint: "https://no.example/x") }
      assert_equal "Try again later.", flash[:alert]
    end
  end

  test "the phone's files: the worker keeps nothing and the manifest names icons that exist" do
    get "/service-worker.js"
    assert_equal "text/javascript", response.media_type
    assert_no_match(/caches|"fetch"/, response.body)
    assert_no_match(/max-age=[1-9]/, response.headers["Cache-Control"])
    get "/manifest.webmanifest"
    manifest = JSON.parse(response.body) # rubocop:disable Rails/ResponseParsedBody -- its type is not JSON's
    assert_equal "standalone", manifest["display"]
    assert_equal %w[192x192 512x512], manifest["icons"].reject { |icon| icon["purpose"] }.pluck("sizes") - ["180x180"]
    manifest["icons"].each do |icon|
      path, version = icon["src"].split("?v=")
      assert_equal Digest::SHA256.file(Rails.public_path.join(path.delete_prefix("/"))).hexdigest.first(8), version
    end
    get root_path
    assert_select "link[rel=manifest][href='/manifest.webmanifest']"
    get privacy_path
    assert_select "[data-privacy-phone-notices]"
  end

  test "the big-screen pages keep their own address on a Home Screen: no manifest there" do
    event = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer), state: :swiss)
    event.rounds.create!(type: SwissRound, number: 1).update!(published: true)
    [play_timer_path(event.slug), play_screen_path(event.slug), play_event_path(event.slug)].each do |page|
      get page
      assert_response :success, page
      assert_select "link[rel=apple-touch-icon]"
      assert_select "link[rel=manifest]", count: page == play_event_path(event.slug) ? 1 : 0
    end
  end

  test "the privacy page counts the device's cookie" do
    get privacy_path(locale: :en)
    assert_select "[data-privacy-phone-cookie]", text: /recognises this device/
  end

  test "without the key nothing of it exists" do
    ENV.delete("VAPID_PRIVATE_KEY")
    sign_in
    %w[/service-worker.js /manifest.webmanifest].each do |path|
      get path
      assert_response :not_found
    end
    turn_on
    assert_response :not_found
    [account_path(section: "phone"), notifications_path, privacy_path].each do |page|
      get page
      assert_select "link[rel=manifest], [data-account-phone-notices], [data-phone-notices-link], " \
                    "[data-privacy-phone-notices], [data-privacy-phone-cookie]", count: 0
    end
  end
end
