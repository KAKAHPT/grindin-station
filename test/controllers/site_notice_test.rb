# frozen_string_literal: true

require "test_helper"

# The strip at the top of the site (Announcement, owner, 2026-12-26).
class SiteNoticeTest < ActionDispatch::IntegrationTest
  setup do
    @event = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                     state: :registration_open)
    @notice = Announcement.create!(place: "top", audience: "everyone", kind: "urgent",
                                   body_en: "Results do not <b>save</b>.",
                                   body_pt: "Os resultados não entram.", link: "https://example.com/help",
                                   starts_at: 1.minute.ago, ends_at: 1.hour.from_now)
  end

  test "every page of the site has it, above the top bar, in the reader's language" do
    [root_path, events_path, play_event_path(@event.slug), privacy_path, new_session_path].each do |path|
      get path
      assert_select "[data-site-notice='#{@notice.id}']", { count: 1, text: %r{Results do not <b>save</b>} }, path
      assert_operator response.body.index("data-site-notice"), :<, response.body.index("data-topbar"), path
    end
    get events_path(locale: :pt)
    assert_select "[data-site-notice]", text: /Os resultados não entram/
    assert_select "[data-site-notice] a[href='https://example.com/help']", text: I18n.t("site_notice.more", locale: :pt)
  end

  test "the big screen, the timer and printed pages do not" do
    round = @event.rounds.create!(type: SwissRound, number: 1)
    round.update!(published: true)
    post session_path, params: { session: { email_address: users(:organizer_user).email_address,
                                            password: "password123" } }
    [play_screen_path(@event.slug), play_timer_path(@event.slug),
     print_organizer_tournament_round_path(@event, round), slips_organizer_tournament_round_path(@event, round)]
      .each do |path|
        get path
        assert_response :success, path
        assert_select "[data-site-notice]", { count: 0 }, path
      end
  end

  test "once closed on a device it stays closed there; a cookie of rubbish changes nothing" do
    cookies[:closed_notices] = @notice.id
    get events_path
    assert_select "[data-site-notice]", 0

    cookies[:closed_notices] = "nonsense'.%00"
    get events_path
    assert_response :success
    assert_select "[data-site-notice]", 1
  end

  test "with nothing to say the page is as it was" do
    @notice.update!(taken_down_at: Time.current)
    get events_path

    assert_select "[data-site-notice]", 0
  end

  test "under the bell: the text with the site's mark, open to its link" do
    user = users(:player_one)
    notice = Announcement.create!(place: "bell", audience: "everyone", body_en: "Big update on Monday.", link: "https://example.com/new")
    Notification.create!(user: user, kind: "announcement", subject: notice)
    post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
    get notifications_path

    assert_select "[data-notification]" do
      assert_select "[data-notification-icon=site] svg.gsm"
      assert_select "a[href='https://example.com/new']", text: "Big update on Monday."
    end
  end

  test "the privacy page names the cookie" do
    get privacy_path

    assert_match I18n.t("site_notice.privacy_cookie"), CGI.unescapeHTML(response.body)
  end
end
