# frozen_string_literal: true

require "application_system_test_case"

# The public event page on a 375 px phone: one header card, no list of players, the player saves a decklist.
class PlayEventPhoneTest < ApplicationSystemTestCase # rubocop:disable Metrics/ClassLength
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

    # Told for a few seconds in the corner under the top bar, not in a box over the page (owner, 2026-12-24).
    assert_selector "#notices [data-flash]", text: "#{@tournament.name}: decklist saved"
    assert_no_selector "[data-flash]", wait: 6 # it leaves after 4 s
    assert_field "Your decklist", with: "https://moxfield.com/decks/phone"
    assert_equal "https://moxfield.com/decks/phone", @me.reload.decklist
    assert_equal 375, page.evaluate_script("window.innerWidth")
    assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=, 375
  end

  # Owner, 2026-12-24: the way in is the first thing on a phone (the Euro's card and the organizer were above it); the
  # organizer closes the page. On a computer the organizer sits under the registration, at the right of About.
  test "a phone reads the registration, About, then the organizer; a computer has the last beside About" do
    use_phone_viewport(width: 375, height: 812)
    visit play_event_path(@tournament.slug)
    assert_selector "[data-registration]"
    assert_equal %w[registration about organizer], cards_by("top")

    page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
    page.driver.browser.manage.window.resize_to(1280, 900)
    visit play_event_path(@tournament.slug)
    assert_selector "[data-registration]"
    assert_equal "about", cards_by("left").first
    assert_equal %w[registration organizer], cards_by("top") - ["about"]
  end

  # Owner, 2026-12-25: a registered player too, with the You card in the registration's place.
  test "on a phone a registered player reads You, About, then the organizer" do
    use_phone_viewport(width: 375, height: 812)
    sign_in_as(@me.player.user)
    visit play_event_path(@tournament.slug)
    assert_equal %w[registration about organizer], cards_by("top", registration: "[data-you]")
  end

  test "the event's pages open as a menu from the left on a phone, and the standings sit in a framed card" do
    use_phone_viewport(width: 375, height: 812)
    sign_in_as(@me.player.user)
    visit play_event_path(@tournament.slug)

    assert_selector "[data-tabs-drawer-here]", visible: :visible, text: "Event"
    assert_no_selector "nav[data-play-nav]", visible: :visible
    find("[data-tabs-drawer-open]").click
    # Owner, 2026-12-12: the new look's dark glass, as in the league and Organizer mode menus.
    assert_equal "rgba(24, 27, 31, 0.92)",
                 evaluate_script("getComputedStyle(document.querySelector('.tabs-drawer')).backgroundColor")
    within("nav[data-play-nav]") do
      assert_link "Event"
      assert_link "Pairings"
      assert_link "My table"
      click_link "Standings"
    end
    assert_current_path play_standings_path(@tournament.slug)
    assert_selector "[data-tabs-drawer-here]", text: "Standings"
    left = page.evaluate_script("document.querySelector('[data-standings-card]').getBoundingClientRect().left")
    assert_operator left, :>=, 8
    # The table scrolls sideways inside its card but cannot be dragged past its edges (no rubber band, owner
    # 2026-12-05).
    assert_equal "none", page.evaluate_script(
      "getComputedStyle(document.querySelector('[data-standings-card] .overflow-x-auto')).overscrollBehaviorX"
    )
  end

  # Tournament standings on a phone: Rank, Player, Pts, Win % and OWP fit the card, with no sideways scroll even
  # for a long name (W-L-D shows from wider screens on; owner, 2026-12-05). No "You" chip since 2026-12-14 (owner: it
  # only took the name's room).
  test "the standings fit a phone: no OWP or W-L-D columns, names keep their room, no sideways scroll" do
    open_standings_on_a_phone

    within("[data-standings-card] thead") do
      assert_no_selector "th", text: "OWP", visible: :visible
      assert_no_selector "th", text: I18n.t("standings.columns.wld"), visible: :visible
    end
    assert_no_selector "tr[data-me] [data-you]"
    fits = page.evaluate_script(<<~JS)
      (() => {
        const scroller = document.querySelector("[data-standings-card] .overflow-x-auto");
        const name = document.querySelector("tr[data-me] .sx-name").getBoundingClientRect();
        return [scroller.scrollWidth <= scroller.clientWidth, name.width >= 80];
      })()
    JS
    assert_equal [true, true], fits
  end

  # Owner, 2026-12-06: the rank column was 48 px wide and a row without a picture kept an empty slot, so a wide gap
  # sat between the place and the name while names were cut. Rank is as wide as three digits need; the player block
  # (picture or initial, then the name; new look 2026-12-12) follows.
  test "on a phone the rank column is just wide enough for three digits and the name starts right after it" do
    open_standings_on_a_phone

    facts = page.evaluate_script(<<~JS)
      (() => {
        const table = document.querySelector("[data-standings-card] table");
        const cell = table.querySelector("tbody tr th");
        const place = cell.querySelector("span");
        const name = table.querySelector("tbody tr th + th [data-who]").getBoundingClientRect();
        const gap = name.left - place.getBoundingClientRect().right;
        place.textContent = "100";
        const big = place.getBoundingClientRect(), box = cell.getBoundingClientRect();
        const head = table.querySelector("thead th"), label = head.querySelector("span").getBoundingClientRect();
        return { rank: box.width, gap: gap, fits: big.left >= box.left && big.right <= box.right,
                 head: label.left >= head.getBoundingClientRect().left && label.right <= head.getBoundingClientRect().right };
      })()
    JS
    assert_operator facts["rank"], :<=, 38, "the rank column is narrow"
    assert_operator facts["gap"], :<=, 20, "the player block starts right after the place"
    assert facts["fits"], "a three-digit place fits its cell"
    assert facts["head"], "the header fits its cell"
  end

  test "on a phone a row's + opens OWP and W-L-D under it, without adding empty columns" do
    open_standings_on_a_phone
    detail = "tr[data-standing-detail]"
    assert_no_selector detail, visible: :visible

    find("tr[data-me] [data-standing-more]").click
    opened = find(detail, visible: :visible)
    assert_includes opened.text, "OWP"
    assert_includes opened.text, I18n.t("standings.columns.wld")
    edge_gap = page.evaluate_script(<<~JS)
      (() => {
        const more = document.querySelector("tr[data-me] [data-standing-more]").getBoundingClientRect();
        return document.querySelector("[data-standings-card]").getBoundingClientRect().right - more.right;
      })()
    JS
    assert_operator edge_gap, :<=, 20, "the open detail row adds no empty columns: the + stays at the card's right edge"

    find("tr[data-me] [data-standing-more]").click
    assert_no_selector detail, visible: :visible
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

  private

  # The page's three cards in the order of one edge of their boxes.
  def cards_by(edge, registration: "[data-registration]")
    page.evaluate_script(<<~JS, edge, registration)
      Object.entries({ registration: arguments[1], about: "[data-about]", organizer: "[data-event-organizer-card]" })
        .map(([name, css]) => [name, document.querySelector(css).getBoundingClientRect()[arguments[0]]])
        .sort((a, b) => a[1] - b[1]).map(([name]) => name)
    JS
  end

  def open_standings_on_a_phone
    @me.player.user.update!(name: "Maximiliano Bartolomeu Vasconcelos")
    @tournament.update_column(:state, :swiss) # rubocop:disable Rails/SkipsModelValidations
    use_phone_viewport(width: 375, height: 812)
    sign_in_as(@me.player.user)
    visit play_standings_path(@tournament.slug)
  end
end
