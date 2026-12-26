# frozen_string_literal: true

require "application_system_test_case"

# The feed as a list (owner's option A, 2026-12-25), used as a person does: on a computer writing and the filters stand
# at the right; under 1024 px each opens from its button, and the first post is near the top.
class FeedListSystemTest < ApplicationSystemTestCase # rubocop:disable Metrics/ClassLength
  WIDTHS = [360, 390, 430, 640, 768, 912, 1023, 1024, 1180, 1280, 1440].freeze
  # A long event name is cut with "…" by its line, so the link inside it is left out.
  PAST_THE_EDGE = <<~JS
    [...document.querySelectorAll("[data-feed] *:not(.fd-event > a)")].filter((el) => el.checkVisibility()).filter((el) => {
      const box = el.getBoundingClientRect();
      return box.width && (box.right > innerWidth + 0.5 || box.left < -0.5);
    }).map((el) => el.outerHTML.slice(0, 120)).slice(0, 5)
  JS

  setup do
    Posts::Feed.resume!
    Posts::Feed.allow_posting!
    @organizer = users(:organizer_user)
    @event = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer), state: :finished)
    @event.update_columns(name: "Grindin Open Braga com um nome bastante comprido 2026") # rubocop:disable Rails/SkipsModelValidations
    @event.event_participants.first.update_columns(final_position: 1, commander: "Kinnan, Bonder Prodigy") # rubocop:disable Rails/SkipsModelValidations
    @result = Post.create!(user: @organizer, event: @event, kind: "result", body: "Won")
    @note = Post.create!(user: @organizer, event: @event, kind: "note", body: "Thanks for coming.")
    @player = @event.event_participants.second.player.user
    @player.update!(password: "password123")
    sign_in_as(@player)
  end

  teardown { page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride") }

  test "nothing passes the edge of the screen, in three languages, from a small phone to a computer" do
    %w[en pt es].each do |locale|
      visit feed_path(locale: locale, sort: "top", organizer: @organizer.handle)
      WIDTHS.each do |width|
        use_phone_viewport(width: width, height: 844)
        past = page.evaluate_script(PAST_THE_EDGE)
        assert_empty past, "#{locale} at #{width} px: #{past.join("\n")}"
      end
    end
  end

  test "computer: Everyone and Following are in reach, and a post is written at the right" do
    visit feed_path
    assert_selector "[data-feed-view] a[aria-current]", text: "Everyone"
    assert_no_selector "[data-feed-write]"
    click_on "Following"
    assert_selector "[data-feed-view] a[aria-current]", text: "Following"
    click_on "Everyone"
    assert_selector "[data-feed-view] a[aria-current]", text: "Everyone"

    fill_in "How did the tournament go?", with: "Three rounds and the final."
    click_on "Post"
    assert_selector "[data-post-body]", text: "Three rounds and the final."
  end

  test "phone: the first post is near the top, and writing opens over the page" do
    use_phone_viewport
    visit feed_path
    assert_operator page.evaluate_script("document.querySelector('[data-post]').getBoundingClientRect().top"), :<, 230

    find("[data-feed-write]").click
    assert_equal "TEXTAREA", page.evaluate_script("document.activeElement.tagName")
    fill_in "How did the tournament go?", with: "What an asshole"
    click_on "Post"
    assert_selector "#feed_write_error", text: /not allowed/
    assert_field "How did the tournament go?", with: "What an asshole"

    fill_in "How did the tournament go?", with: "Good games."
    click_on "Post"
    assert_selector "[data-post-body]", text: "Good games."
    assert_no_selector "dialog[open]"
  end

  test "phone: the filters open from below, and what is chosen there shows as a chip" do
    use_phone_viewport
    visit feed_path
    find("[data-feed-filters]").click
    click_on "Top this week"
    assert_no_selector "dialog[open]"
    assert_selector "[data-chip]", text: "Top this week"
    find("[data-chip] a").click
    assert_no_selector "[data-chip]"
  end

  test "a tablet turned on its side with the writing open: the page is free again and the text stays" do
    use_phone_viewport(width: 834, height: 1194)
    visit feed_path
    find("[data-feed-write]").click
    fill_in "How did the tournament go?", with: "Half a story"
    use_phone_viewport(width: 1194, height: 834)
    assert_no_selector "dialog:modal"
    assert_field "How did the tournament go?", with: "Half a story"
    click_on "Following"
    assert_selector "[data-feed-view] a[aria-current]", text: "Following"
  end

  test "computer: with the rules unfolded the last filter is still in reach" do
    use_phone_viewport(width: 1280, height: 720)
    visit feed_path
    find("[data-feed-policy] summary").click
    page.execute_script("document.querySelector('.fd-side').scrollTo(0, 9999)")
    bottom = page.evaluate_script("document.querySelector('[data-feed-organizer]').getBoundingClientRect().bottom")
    assert_operator bottom, :<=, 720
  end

  test "the bolt lights in place, without moving the page" do
    visit feed_path
    page.execute_script("window.samePage = true")
    bolt = "#like_post_#{@note.id} button"
    find(bolt).click
    assert_selector "#{bolt}[aria-pressed=true]", text: "1"
    colour = page.evaluate_script("getComputedStyle(document.querySelector('#{bolt} svg')).color")
    assert_equal "rgb(243, 207, 91)", colour
    find(bolt).click
    assert_selector "#{bolt}[aria-pressed=false]", text: "0"
    assert page.evaluate_script("window.samePage")
  end

  test "a result card opens its event from anywhere but the bolt" do
    visit feed_path
    find("#like_post_#{@result.id} button").click
    assert_selector "#like_post_#{@result.id} button[aria-pressed=true]"
    find("[data-post='#{@result.id}'] [data-result-facts]").click(x: 40, y: 2)
    assert_current_path play_metagame_path(@event.slug), ignore_query: true
  end

  test "Report asks first and says so on the post" do
    visit feed_path
    find("[data-post='#{@note.id}'] [data-post-menu] summary").click
    accept_confirm { click_on "Report" }
    assert_selector "[data-post='#{@note.id}'] [data-post-reported]"
  end
end
