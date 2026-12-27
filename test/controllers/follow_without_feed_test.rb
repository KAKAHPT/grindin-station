# frozen_string_literal: true

require "test_helper"

# Following an organizer works with the Social feed off, as on the real site (owner, 2026-12-22): it is what brings
# their new events to the bell. Following a player only serves the feed, so it stays with it.
class FollowWithoutFeedTest < ActionDispatch::IntegrationTest
  setup do
    Features.settings = Features.settings.merge(feed: false)
    @organizer = users(:organizer_user)
    @organizer.update!(handle: "loja", visibility: "private")
    @fan = users(:player_one)
    @fan.update!(password: "password123")
    post session_path, params: { session: { email_address: @fan.email_address, password: "password123" } }
  end

  teardown { Features.settings = nil }

  test "the organizer page follows, counts and unfollows" do
    get organizer_profile_path("loja")
    assert_select "[data-organizer-actions] form[action*='/follows/loja'] button[data-follow=on]"
    assert_select "[data-stat=followers]", 0

    post follow_path("loja"), headers: { "Referer" => organizer_profile_url("loja") }
    assert_redirected_to organizer_profile_url("loja")
    assert @fan.following?(@organizer)

    get organizer_profile_path("loja")
    assert_select "button[data-follow=off]"
    assert_select "[data-stat=followers]", "1 follower"
    delete follow_path("loja")
    assert_not @fan.reload.following?(@organizer)
  end

  test "the confirmation gives the organizer's name, never the account's" do
    @organizer.event_organizer.update!(name: "Loja Dragão")
    @organizer.update!(name: "Ana Particular")
    post follow_path("loja", locale: :en)
    assert_equal "You now follow Loja Dragão. Their new events will show here.", flash[:bell_notice]
    delete follow_path("loja", locale: :en)
    assert_equal "You no longer follow Loja Dragão.", flash[:bell_notice]
  end

  test "a new event still rings its followers" do
    @fan.follows.create!(followed: @organizer)
    event = TournamentBuilder.build(players: 0, organizer: @organizer.event_organizer, state: :registration_open)
    event.update_columns(followers_told_at: nil) # rubocop:disable Rails/SkipsModelValidations
    Follows::NewEvent.announce(event)
    assert_equal [@fan.id], Notification.where(kind: "followed_event", subject: event).pluck(:user_id)
  end

  test "switched on later, the feed already shows whoever was followed before" do
    post follow_path("loja")
    event = TournamentBuilder.build(players: 0, organizer: @organizer.event_organizer, state: :finished)
    Post.create!(user: @organizer, event: event, kind: "note", body: "See you next month")
    Features.settings = nil
    get feed_path(scope: "following")
    assert_includes response.body, "See you next month"
  end

  test "a player cannot be followed, but can still be let go" do
    player = users(:player_two)
    player.update!(handle: "jogadora", visibility: "public")
    get profile_path("jogadora")
    assert_select "[data-profile-follow], [data-follow-counts]", count: 0
    post follow_path("jogadora")
    assert_response :not_found
    @fan.follows.create!(followed: player)
    delete follow_path("jogadora")
    assert_not @fan.reload.following?(player)
  end

  test "with the organizer pages off too, following is not there" do
    Features.settings = Features.settings.merge(organizers: false)
    post follow_path("loja")
    assert_response :not_found
  end
end
