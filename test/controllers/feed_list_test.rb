# frozen_string_literal: true

require "test_helper"

# The feed as one plain list: a line per post, results with the winner, one way to write, the bolt
# changed in place, short times, Report and Remove behind the three dots.
class FeedListTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
  setup do
    Posts::Feed.resume!
    Posts::Feed.allow_posting!
    @organizer = users(:organizer_user)
    @t = finished
    @player = @t.event_participants.first.player.user
    @player.update!(password: "password123")
  end

  # Two of them: a picture read for each event would be stopped here.
  test "a circuit's page lists its tournaments' winners with their pictures" do
    circuit = circuits(:standard_circuit)
    2.times do
      tournament = finished
      tournament.update!(circuit: circuit)
      tournament.event_participants.first.update_columns(final_position: 1) # rubocop:disable Rails/SkipsModelValidations
      Post.create!(user: @organizer, event: tournament, kind: "result", body: "Somebody won")
    end

    get circuit_path(circuit)

    assert_select "[data-circuit-feed] [data-post-kind=result] .fd-pic", 2
  end

  test "a result is a line: who won, the event, the winner's commander and the players, open from anywhere" do
    winner = @t.event_participants.second
    winner.update_columns(final_position: 1, commander: "Kinnan, Bonder Prodigy") # rubocop:disable Rails/SkipsModelValidations
    result = Post.create!(user: @organizer, event: @t, kind: "result", body: "Somebody won")

    get feed_path

    card = "[data-post='#{result.id}'][data-post-kind=result]"
    assert_select "#{card} b", text: winner.real_name
    # The event's Metagame tab: the commanders are what a result makes one want to see (2026-12-26).
    assert_select "#{card} a[data-row-hit][href=?]", play_metagame_path(@t.slug)
    assert_select "#{card} small a[href=?]", play_metagame_path(@t.slug)
    assert_select "#{card} [data-result-facts]", text: "Won with Kinnan, Bonder Prodigy, 4 players"
    assert_select "#{card} [data-post-body]", count: 0
  end

  test "a winner without a commander: the line still says what happened" do
    @t.event_participants.first.update_columns(final_position: 1, commander: nil, decklist: nil) # rubocop:disable Rails/SkipsModelValidations
    result = Post.create!(user: @organizer, event: @t, kind: "result", body: "Somebody won")

    get feed_path

    assert_select "[data-post='#{result.id}'] [data-result-facts]", text: "Won the tournament, 4 players"
  end

  test "a result whose tournament was reopened has no winner to show: its text stays" do
    result = Post.create!(user: @organizer, event: @t, kind: "result", body: "Rita won the final")

    get feed_path

    assert_select "[data-post='#{result.id}'] [data-post-body]", text: "Rita won the final"
  end

  test "the winners and their figures are read once for the whole list" do
    4.times do
      event = finished
      event.event_participants.first.update_columns(final_position: 1) # rubocop:disable Rails/SkipsModelValidations
      Post.create!(user: @organizer, event: event, kind: "result", body: "Won")
    end

    queries = []
    counter = ->(*, payload) { queries << payload[:sql] if payload[:sql].include?('FROM "event_participants"') }
    ActiveSupport::Notifications.subscribed(counter, "sql.active_record") { get feed_path }

    assert_select "[data-post-kind=result] [data-result-facts]", 4
    assert_operator queries.size, :<=, 2
  end

  test "one form writes: about an event played, the newest chosen while it is recent, or about none" do
    sign_in(@player)
    get feed_path

    assert_select "form[data-feed-composer]", 1
    assert_select "[data-feed-composer] option", 2
    assert_select "[data-feed-composer] option[selected][value='#{@t.id}']"

    @t.update_columns(start_time: 2.months.ago, end_time: 2.months.ago) # rubocop:disable Rails/SkipsModelValidations
    get feed_path
    assert_select "[data-feed-composer] option[selected]:not([value=''])", count: 0
  end

  test "someone with no event to write about is not asked for one" do
    sign_in(newcomer)
    get feed_path

    assert_select "form[data-feed-composer] textarea"
    assert_select "[data-feed-composer] select", count: 0
  end

  test "a refused post keeps what was written: the reason comes beside the button" do
    sign_in(@player)
    post feed_posts_path, params: { post: { event_id: "", body: "What an asshole" } }, as: :turbo_stream

    assert_response :unprocessable_content
    assert_select "turbo-stream[action=update][target=feed_write_error]", text: /not allowed/
    assert_equal 0, Post.count
  end

  test "an event that is gone by the time of sending is refused, not turned into a thought" do
    sign_in(@player)
    post feed_posts_path, params: { post: { event_id: SecureRandom.uuid, body: "Great day" } }

    assert_redirected_to feed_path
    assert_equal 0, Post.count
  end

  test "the bolt changes in place, and back" do
    target = Post.create!(user: @organizer, event: @t, kind: "note", body: "Thanks")
    sign_in(@player)

    post like_feed_post_path(target), as: :turbo_stream
    assert_select "turbo-stream[target=like_post_#{target.id}] button[aria-pressed=true]", text: "1"
    post like_feed_post_path(target), as: :turbo_stream
    assert_select "turbo-stream[target=like_post_#{target.id}] button[aria-pressed=false]", text: "0"
  end

  test "Report is behind the three dots of others' posts, Remove of one's own; a visitor has no dots" do
    mine = Post.create!(user: @player, event: @t, body: "Mine")
    theirs = Post.create!(user: @organizer, event: @t, kind: "note", body: "Theirs")

    get feed_path
    assert_select "[data-post-menu]", count: 0

    sign_in(@player)
    get feed_path
    assert_select "[data-post='#{mine.id}'] [data-post-menu] [data-post-remove]"
    assert_select "[data-post='#{mine.id}'] [data-post-report]", count: 0
    assert_select "[data-post='#{theirs.id}'] [data-post-menu] [data-post-report]"
    assert_select "[data-post='#{theirs.id}'] [data-post-remove]", count: 0

    post report_feed_post_path(theirs)
    get feed_path
    assert_select "[data-post='#{theirs.id}'] [data-post-report]", count: 0
    assert_select "[data-post='#{theirs.id}'] [data-post-reported]"
  end

  test "times are short, and a date once a month has passed" do
    { 5.seconds => "now", 5.minutes => "5 min", 3.hours => "3 h", 1.day => "1 day", 6.days => "6 days" }
      .each { |ago, text| assert_equal text, ApplicationController.helpers.post_time(ago.ago) }

    travel_to Time.zone.local(2026, 12, 25, 12) do
      assert_equal "3 Nov", ApplicationController.helpers.post_time(Time.zone.local(2026, 11, 3))
      assert_equal "3 Nov 2025", ApplicationController.helpers.post_time(Time.zone.local(2025, 11, 3))
    end
  end

  test "a filter the page cannot show otherwise is a chip that takes it off" do
    get feed_path(event: @t.id)
    assert_select "[data-feed-chips] [data-chip]", count: 0 # no post about it: not a filter

    Post.create!(user: @organizer, event: @t, kind: "note", body: "Thanks")
    get feed_path(event: @t.id)
    assert_select "[data-feed-chips] [data-chip]", text: /#{@t.name}/
    assert_select "[data-feed-chips] a[href=?]", feed_path(scope: "everyone")
  end

  test "with 1v1 paused an old link of one of its formats shows every post" do
    Features.settings = Features::NAMES.index_with(true).merge(one_v_one: false)

    get feed_path(play: "legacy")

    assert_response :success
    assert_select "[data-feed-chips] [data-chip]", text: /Legacy/, count: 0
  ensure
    Features.settings = nil
  end

  test "the rules are by the button for whoever writes, and at the end for whoever reads" do
    get feed_path
    assert_select "[data-feed-policy]", 1
    assert_select "[data-feed-composer] [data-feed-policy]", count: 0

    sign_in(@player)
    get feed_path
    assert_select "[data-feed-policy]", 1
    assert_select "[data-feed-composer] [data-feed-policy] li", I18n.t("feed.policy.rules").size
  end

  # A post about no event has no event to name.
  test "a reported thought is listed on /admin/feed" do
    thought = Post.create!(user: @player, kind: "thought", body: "Hm")
    thought.update_columns(reports_count: 1) # rubocop:disable Rails/SkipsModelValidations
    @organizer.update_columns(admin: true) # rubocop:disable Rails/SkipsModelValidations
    sign_in(@organizer)

    get admin_feed_path

    assert_response :success
    assert_select "[data-reported-post='#{thought.id}']"
  end

  private

  def finished
    TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer), state: :finished)
  end

  def newcomer
    User.create!(name: "New", email_address: "new-#{SecureRandom.hex(3)}@example.com", password: "password123")
  end

  def sign_in(user)
    post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
  end
end
