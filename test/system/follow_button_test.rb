# frozen_string_literal: true

require "application_system_test_case"

# Follow on an organizer's page: dark glass with a plus; then Following, with a tick and a gold edge, which unfollows.
class FollowButtonTest < ApplicationSystemTestCase
  FITS = <<~JS
    (() => {
      const boxes = [...document.querySelectorAll(".og-links a, .follow-btn")].map((el) => el.getBoundingClientRect());
      return [new Set(boxes.slice(0, -1).map((box) => Math.round(box.top))).size, boxes.every((box) => box.right <= innerWidth - 12)];
    })()
  JS

  setup do
    @organizer = event_organizers(:standard_organizer)
    @organizer.update!(links: EventOrganizer::LINK_ICONS.keys.index_with { |key| "https://example.com/#{key}" })
    @organizer.user.update!(handle: "loja-follow")
    sign_in_as(users(:player_two))
  end

  test "Follow, Following and back, each with its look" do
    visit organizer_profile_path("loja-follow")
    assert_equal "rgba(255, 255, 255, 0.08)", colour(:backgroundColor)
    click_button "Follow", exact: true
    assert_button "Following"
    find("h1").hover # off the button, which is lighter under the mouse
    assert_equal "rgba(236, 184, 84, 0.75)", colour(:borderTopColor)
    assert_equal "rgba(20, 22, 25, 0.88)", colour(:backgroundColor)
    click_button "Following"
    assert_button "Follow", exact: true
  end

  test "six links and Following fit one line of a phone, in every language" do
    users(:player_two).follows.create!(followed: @organizer.user)
    [390, 360].product(%i[en pt es]).each do |width, locale|
      use_phone_viewport(width: width)
      visit organizer_profile_path("loja-follow", locale: locale)
      assert_selector ".follow-btn[aria-pressed=true]"
      assert_equal [1, true], page.evaluate_script(FITS), "#{width} px, #{locale}"
    end
  end

  private

  def colour(name) = find("[data-follow]").evaluate_script("getComputedStyle(this).#{name}")
end
