# frozen_string_literal: true

require "application_system_test_case"

# The deck check's cards are ticked one by one: how many are ticked, only the missing ones, the search over the whole
# list, and the ticks kept on the device until the check is saved.
class DeckCheckTicksTest < ApplicationSystemTestCase # rubocop:disable Metrics/ClassLength -- one short test per thing the ticks do
  setup do
    @tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
    @tournament.rounds.create!(type: SwissRound, number: 1).update!(published: true, started_at: Time.current)
    deck = decks(:four_c_p).data.deep_dup
    deck["cards"] << { "name" => "Island", "quantity" => 12, "group" => "Land" }
    @tournament.event_participants.each do |entry|
      entry.update_columns(deck_snapshot: deck, deck_snapshot_at: 1.day.ago) # rubocop:disable Rails/SkipsModelValidations
    end
    sign_in_as(users(:organizer_user))
  end

  test "a tap anywhere on the line ticks the card, and only the missing ones can be shown" do
    open_check
    assert_ticked 0
    tick "Island"
    assert_ticked 12
    assert_equal "rgb(148, 201, 168)", page.evaluate_script(<<~JS)
      getComputedStyle(document.querySelector(".deck-ticks input:checked")).backgroundColor
    JS
    tick "Dark Ritual"
    assert_ticked 13
    tick "Dark Ritual"
    assert_ticked 12

    find(".deck-ticks-bar label").click
    assert_no_selector "[data-deck-check-list] li", text: "Island"
    assert_selector "[data-deck-group] h4", text: "Lands (1)"
    ["Kraum", "Tymna", "Thassa", "Dark Ritual", "Underground Sea"].each { |name| tick(name) }
    assert_ticked 17
    assert_no_selector "[data-deck-check-list] li"
    assert_text "Every card is ticked."
  end

  test "a search looks through the whole list, also while only the missing ones show" do
    open_check
    tick "Island"
    find(".deck-ticks-bar label").click
    find("[data-deck-check-search]").set("isl")
    assert_selector "[data-deck-check-list] li", count: 1, text: "Island"
    find("[data-deck-check-search]").set("zzz")
    assert_text I18n.t("organizer.judge_tools.check.no_card")
  end

  test "the ticks stay when the window is closed by mistake and go once the check is saved" do
    open_check
    tick "Island"
    find("[data-modal-card] .close-x").click
    assert_no_selector ".deck-check"
    open_check
    assert_ticked 12

    click_button "Save deck check"
    assert_no_selector ".deck-check"
    open_check
    assert_ticked 0

    tick "Island"
    find(".check-choice-problem").click
    fill_in "deck_check[body]", with: "99 cards"
    find("[data-deck-check-save]").click
    assert_no_selector ".deck-check"
    open_check
    assert_ticked 0
  end

  test "another player's list starts with nothing ticked, and a check left halfway is forgotten after a day" do
    open_check
    tick "Island"
    open_check(seat: 1)
    assert_ticked 0

    page.execute_script(<<~JS)
      for (const [key, kept] of Object.entries(localStorage)) if (key.startsWith("grindin:deck-check:"))
        localStorage.setItem(key, JSON.stringify({ ...JSON.parse(kept), at: Date.now() - 25 * 3600 * 1000 }));
    JS
    open_check
    assert_ticked 0
  end

  test "on a phone the lines are tall enough for a finger and nothing runs past the screen" do
    # As long as a real list, so the window scrolls.
    long = decks(:four_c_p).data.deep_dup
    long["cards"] += Array.new(60) { |i| { "name" => "Card #{i}", "quantity" => 1, "group" => "Artifact" } }
    @tournament.event_participants.update_all(deck_snapshot: long) # rubocop:disable Rails/SkipsModelValidations
    use_phone_viewport
    open_check
    boxes = page.evaluate_script(<<~JS)
      [...document.querySelectorAll(".deck-ticks label, .deck-ticks-bar")].map((el) => { const box = el.getBoundingClientRect(); return [box.height, box.left, box.right] })
    JS
    assert(boxes.all? { |_, left, right| left >= 0 && right <= 390 })
    assert(boxes.drop(1).all? { |height,| height >= 44 })

    page.execute_script("[...document.querySelectorAll('.deck-ticks li')].at(-1).scrollIntoView({ block: 'end' })")
    assert_operator page.evaluate_script("document.querySelector('.deck-ticks-bar').getBoundingClientRect().top"), :<,
                    60
    tick "Underground Sea"
    assert_selector ".deck-ticks-bar p", text: "1 of 65 ticked"
  end

  test "with only the missing ones in sight, the keyboard goes on to the card after the one ticked" do
    open_check
    find(".deck-ticks-bar label").click
    page.execute_script(<<~JS)
      [...document.querySelectorAll(".deck-ticks li")].find((li) => li.textContent.includes("Dark Ritual"))
        .querySelector("input").focus();
    JS
    page.driver.browser.action.send_keys(:space).perform
    assert_ticked 1
    page.driver.browser.action.send_keys(:space).perform
    assert_ticked 2
    assert_no_selector "[data-deck-check-list] li", text: "Underground Sea"
    assert_selector "[data-deck-check-list] li", text: "Kraum"
  end

  test "the ticks stay when the check was not saved: the session was over" do
    open_check
    tick "Island"
    Session.destroy_all
    click_button "Save deck check"
    assert_no_selector "[data-deck-check-save]"
    kept = page.evaluate_script("Object.keys(localStorage)").grep(/\Agrindin:deck-check:/)
    assert_equal 1, kept.size
  end

  test "a sideboard is a group too, and counts" do
    deck = @tournament.event_participants.first.deck_snapshot
    deck["sideboard"] = [{ "name" => "Pyroblast", "quantity" => 3, "group" => "Instant" }]
    @tournament.event_participants.update_all(deck_snapshot: deck) # rubocop:disable Rails/SkipsModelValidations
    open_check
    assert_selector "[data-deck-group]:last-of-type h4", text: "Sideboard (3)"
    tick "Pyroblast"
    assert_ticked 3, of: 20
  end

  private

  def open_check(seat: 0)
    visit organizer_tournament_judge_calls_path(@tournament)
    all("[data-seat-menu] summary")[seat].click
    find("[data-seat-menu][open] a", text: "Deck check").click
    assert_selector "[data-deck-check-list]"
  end

  def tick(name) = find("[data-deck-check-list] li", text: name).click

  def assert_ticked(count, of: 17) = assert_selector(".deck-ticks-bar p", text: "#{count} of #{of} ticked")
end
