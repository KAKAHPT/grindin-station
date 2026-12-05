# frozen_string_literal: true

require "application_system_test_case"

# The public event page on a 375 px phone: one header card, no list of players, the player saves a decklist.
class PlayEventPhoneTest < ApplicationSystemTestCase
  setup do
    @tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                          state: :registration_open)
    @me = @tournament.event_participants.order(:created_at).first
    @me.player.user.update!(password: "password123")
  end

  test "a player on a phone sees the header card once, no enrolled list, and saves their decklist" do
    use_phone_viewport(width: 375, height: 812)
    sign_in_as(@me.player.user)

    visit play_event_path(@tournament.slug)

    assert_selector ".evhead", count: 1
    assert_selector "[data-event-header] h1", text: @tournament.name
    assert_no_selector "[data-play-header-nav]", visible: :visible
    assert_selector "[data-play-nav-drawer] [data-tabs-drawer-open]", visible: :visible
    assert_no_selector "[data-enrolled], [data-waitlist]"
    others = @tournament.event_participants.where.not(id: @me.id).map(&:name)
    others.each { |name| assert_no_text name }

    within("[data-you]") do
      fill_in "Your decklist", with: "https://moxfield.com/decks/phone"
      click_button "Save"
    end

    assert_selector "[data-flash=notice]"
    assert_field "Your decklist", with: "https://moxfield.com/decks/phone"
    assert_equal "https://moxfield.com/decks/phone", @me.reload.decklist
    assert_equal 375, page.evaluate_script("window.innerWidth")
    assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=, 375
  end

  test "the event's pages open as a menu from the left on a phone, and the standings sit in a framed card" do
    use_phone_viewport(width: 375, height: 812)
    sign_in_as(@me.player.user)
    visit play_event_path(@tournament.slug)

    assert_selector "[data-tabs-drawer-open]", visible: :visible, text: "Event"
    assert_no_selector "nav[data-play-nav]", visible: :visible
    find("[data-tabs-drawer-open]").click
    within("nav[data-play-nav]") do
      assert_link "Event"
      assert_link "Pairings"
      assert_link "My table"
      click_link "Standings"
    end
    assert_current_path play_standings_path(@tournament.slug)
    assert_selector "[data-tabs-drawer-open]", text: "Standings"
    left = page.evaluate_script("document.querySelector('[data-standings-card]').getBoundingClientRect().left")
    assert_operator left, :>=, 8
    # The table scrolls sideways inside its card but cannot be dragged past its edges (no rubber band, owner
    # 2026-12-05).
    assert_equal "none", page.evaluate_script(
      "getComputedStyle(document.querySelector('[data-standings-card] .overflow-x-auto')).overscrollBehaviorX"
    )
  end

  # Tournament standings on a phone: Rank, Player, Pts, Win % and OWP fit the card, with no sideways scroll even
  # for a long name with the You chip (W-L-D shows from wider screens on; owner, 2026-12-05).
  test "the standings fit a phone: OWP instead of W-L-D and no sideways scroll" do
    @me.player.user.update!(name: "Maximiliano Bartolomeu Vasconcelos")
    @tournament.update_column(:state, :swiss) # rubocop:disable Rails/SkipsModelValidations
    use_phone_viewport(width: 375, height: 812)
    sign_in_as(@me.player.user)
    visit play_standings_path(@tournament.slug)

    within("[data-standings-card] thead") do
      assert_selector "th", text: "OWP", visible: :visible
      assert_no_selector "th", text: "W-L-D", visible: :visible
    end
    assert_selector "tr[data-me] [data-you]", visible: :visible
    fits = page.evaluate_script(<<~JS)
      (() => {
        const scroller = document.querySelector("[data-standings-card] .overflow-x-auto");
        const card = document.querySelector("[data-standings-card]").getBoundingClientRect();
        const you = document.querySelector("tr[data-me] [data-you]").getBoundingClientRect();
        return [scroller.scrollWidth <= scroller.clientWidth, you.right <= card.right];
      })()
    JS
    assert_equal [true, true], fits
  end

  test "Drop asks in a dialog first: keeping the place closes it, Drop leaves the event" do
    use_phone_viewport(width: 375, height: 812)
    sign_in_as(@me.player.user)
    visit play_event_path(@tournament.slug)

    within("[data-you]") { click_button "Drop" }
    assert_selector "[data-drop-dialog][open]"
    # Centred on the screen, not stuck to its top corner.
    left, right = page.evaluate_script(<<~JS)
      (() => {
        const r = document.querySelector("[data-drop-dialog]").getBoundingClientRect();
        return [r.left, document.documentElement.clientWidth - r.right];
      })()
    JS
    assert_in_delta left, right, 2
    within("[data-drop-dialog]") { click_button "Keep my place" }
    assert_no_selector "[data-drop-dialog][open]"
    assert EventParticipant.exists?(@me.id)

    within("[data-you]") { click_button "Drop" }
    within("[data-drop-dialog]") { click_button "Drop" }
    assert_no_selector "[data-you]"
    assert_not EventParticipant.exists?(@me.id)
  end
end
