# frozen_string_literal: true

require "application_system_test_case"

# Organizer mode → Community as it is used: choosing players, their menus and the windows they open, on a computer and
# on a phone.
class CommunityTest < ApplicationSystemTestCase # rubocop:disable Metrics/ClassLength
  include CommunityWorld
  include Collaborators

  setup do
    @organizer = other_organizer
    @players =
      Array.new(28) do |i|
        community_player("Player #{format('%02d', i)}", visibility: "public", handle: "pl-#{i}")
      end
    played(@players, on: 3.days.ago.to_date.iso8601)
    @event = open_event("Lisboa Invitational")
    sign_in_as @organizer.user
    visit organizer_community_path(sort: "player")
  end

  def row(index) = find("tr[data-community-player='#{@players[index].id}']")
  def choose(index) = row(index).find_field(type: "checkbox").click
  def actions = find("[data-community-menu=chosen] > summary")

  test "who is chosen stays through a search, another page and another tab, and Clear empties it" do
    assert_selector "[data-community-menu=chosen] > summary[aria-disabled=true]"
    actions.send_keys(:enter)
    assert_no_selector "[data-community-menu=chosen][open]"

    choose(0)
    assert_text "1 selected"
    find("form[data-filter-bar] input[name=q]").fill_in(with: "player 03")
    assert_selector "tr[data-community-player]", count: 1
    choose(3)
    assert_text "2 selected"

    visit organizer_community_path(sort: "player", page: 2)
    choose(26)
    click_link "Champions"
    assert_selector "[data-community-tab-panel=champions]"
    assert_text "3 selected"
    find("[data-community-clear]").click
    assert_no_text "selected"
    visit organizer_community_path(sort: "player")
    assert_no_selector "input.cm-tick:checked"
  end

  test "the page's box chooses the page and offers every match" do
    assert_no_button "Select all 28"
    find("thead input[type=checkbox]").click
    assert_text "25 selected"
    click_button "Select all 28"
    assert_text "28 selected"
    assert_no_button "Select all 28"
    find("thead input[type=checkbox]").click
    assert_text "3 selected"
  end

  test "one match alone is not offered as every match" do
    use_phone_viewport(width: 390, height: 844)
    visit organizer_community_path(sort: "player")
    choose(0)
    assert_button "Select all 28"
    find("form[data-filter-bar] input[name=q]").fill_in(with: "player 03")
    assert_selector "tr[data-community-player]", count: 1
    assert_text "1 selected"
    assert_no_button "Select all 1"
  end

  test "inviting everybody chosen asks first, then marks them and chooses nobody" do
    choose(0)
    choose(1)
    actions.click
    within("[data-community-menu=chosen]") do
      click_button "Invite to an event"
      click_button "Lisboa Invitational"
    end
    within("#modal") do
      assert_text "Invite 2 players to Lisboa Invitational?"
      click_button "Send 2 invitations"
    end
    assert_selector "#notices", text: "2 invitations sent."
    assert_no_selector "#modal h3"
    assert_no_text "selected"
    assert_equal 2, @event.event_invitations.count

    row(0).find("summary").click
    row(0).click_button "Invite to an event"
    assert row(0).has_selector?("[data-community-answer]", text: "Invited")
  end

  test "a player's own menu writes to that player and leaves who is chosen" do
    choose(2)
    row(0).find("summary").click
    row(0).click_button "Send a message"
    within("#modal") do
      assert_text "Message Player 00"
      assert_text "0 of 300"
      fill_in "Message", with: "Hello there"
      assert_text "11 of 300"
      click_button "Send message"
    end
    assert_selector "#notices", text: "Message sent to 1 player."
    assert_text "1 selected"
    assert_equal ["Hello there"], CommunityMessage.pluck(:body)
  end

  test "Escape and Go back close the window with nothing sent" do
    2.times do |i|
      row(0).find("summary").click
      row(0).click_button "Invite to an event"
      row(0).click_button "Lisboa Invitational"
      assert_selector "#modal h3"
      i.zero? ? click_button("Go back") : page.send_keys(:escape)
      assert_no_selector "#modal h3"
    end
    assert_equal 0, @event.event_invitations.count
  end

  test "on a phone the menu is a sheet whose events take the place of its lines, and the filters open from the right" do
    use_phone_viewport(width: 360, height: 780)
    visit organizer_community_path(sort: "player")
    row(0).find("summary").click
    within(row(0)) do
      assert_button "Send a message"
      click_button "Invite to an event"
      assert_text "Invite Player 00 to"
      assert_no_button "Send a message"
      find("button[aria-label=Back]").click
      assert_button "Send a message"
      first("button[aria-label=Close]").click
      assert_no_button "Send a message"
    end

    find("[data-filter-fold-target=button]").click
    assert_selector ".filter-fold-panel[data-open]"
    assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth")
  end
end
