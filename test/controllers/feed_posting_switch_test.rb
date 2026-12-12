# frozen_string_literal: true

require "test_helper"

# The feed's posting switch (owner, 2026-12-12): while it is off, the default, nobody writes on the feed (players,
# organizers, admins); the automatic result posts go on. A site admin turns it on and off on /admin/feed.
class FeedPostingSwitchTest < ActionDispatch::IntegrationTest
  setup do
    @organizer = users(:organizer_user)
    @t = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer), state: :finished)
    @player = @t.event_participants.first.player.user
    @player.update!(password: "password123")
  end

  test "posting is off by default: no composer, no sign-in prompt, and a post sent anyway is refused" do
    assert_not Posts::Feed.posting?

    get feed_path
    assert_select "[data-feed-signin]", count: 0

    [@player, @organizer].each do |user|
      sign_in(user)
      get feed_path
      assert_response :success
      assert_select "[data-feed-composer]", count: 0

      assert_no_difference -> { Post.count } do
        post feed_posts_path, params: { post: { event_id: @t.id, body: "Not now." } }
      end
      assert_redirected_to feed_path
      assert_equal I18n.t("feed.posting_closed"), flash[:alert]
    end
  end

  test "the result post at the end of a tournament is written while posting is off" do
    Tournaments::FinishTournamentJob.perform_now(@t)

    assert Post.exists?(event: @t, kind: "result")
  end

  test "a site admin turns posting on and off; it is audited and the composers follow" do
    @organizer.update_columns(admin: true) # rubocop:disable Rails/SkipsModelValidations
    sign_in(@organizer)
    get admin_feed_path
    assert_select "[data-feed-posting-switch] button", text: I18n.t("admin.feed.posting_allow")

    patch admin_feed_posting_path
    assert Posts::Feed.posting?
    assert AuditEvent.exists?(action: "feed_posting_switched")
    get feed_path
    assert_select "[data-feed-composer]"
    post feed_posts_path, params: { post: { event_id: @t.id, body: "Now we can." } }
    assert Post.exists?(body: "Now we can.")

    get admin_feed_path
    assert_select "[data-feed-posting-switch] button", text: I18n.t("admin.feed.posting_stop")
    patch admin_feed_posting_path
    assert_not Posts::Feed.posting?
    get feed_path
    assert_select "[data-feed-composer]", count: 0
  end

  test "only site admins reach the switch" do
    sign_in(@player)
    patch admin_feed_posting_path

    assert_response :not_found
    assert_not Posts::Feed.posting?
  end

  private

  def sign_in(user)
    post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
  end
end
