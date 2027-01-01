# frozen_string_literal: true

require "application_system_test_case"

# The deck check's minutes for the table in a browser: they follow the clock until the judge types a number, the switch
# takes the field with it, and a refused save keeps the ticks.
class DeckCheckTimeTest < ApplicationSystemTestCase # rubocop:disable Metrics/ClassLength
  setup do
    @event = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
    round = @event.rounds.create!(type: SwissRound, number: 1)
    round.update!(published: true, started_at: Time.current)
    @pod = round.pods.order(:number).first
    @event.event_participants.each do |entry|
      entry.update_columns(deck_snapshot: decks(:four_c_p).data, deck_snapshot_at: 1.day.ago) # rubocop:disable Rails/SkipsModelValidations
    end
    sign_in_as(users(:organizer_user))
  end

  test "the minutes follow the clock and go to the table, and the sheet says so" do
    open_check
    assert_field "deck_check[minutes]", with: "5"
    assert_text "1 minute of deck check, plus 4 in Commander."
    pass(8, 12)
    assert_field "deck_check[minutes]", with: "13"
    assert_text "9 minutes of deck check, plus 4 in Commander."

    click_button "Save deck check"
    assert_selector "[data-table-time-said]", text: "Table 1: 13 min of extra time."
    assert_selector "[data-deck-check=ok]", text: "13 min given to the table"
    assert_equal 13, @pod.reload.extra_time
  end

  test "a typed number stays while the clock goes on, and never more than an hour is offered" do
    open_check
    pass(70, 0)
    assert_field "deck_check[minutes]", with: "60"
    fill_in "deck_check[minutes]", with: "7"
    pass(3, 0)
    assert_selector "[data-table-time-line]", text: /\A7[34] minutes of deck check/
    assert_field "deck_check[minutes]", with: "7"

    click_button "Save deck check"
    assert_selector "[data-table-time-said]", text: "Table 1: 7 min of extra time."
  end

  test "closed by mistake and opened again, the clock goes on with the ticks; once saved it starts again" do
    open_check
    find("[data-deck-check-list] li", text: "Dark Ritual").click
    pass(8, 12)
    assert_field "deck_check[minutes]", with: "13"
    find("[data-modal-card] .close-x").click
    assert_no_selector ".deck-check"
    # The time the window was closed is not part of the check.
    pass(20, 0)
    open_check(visit: false)
    assert_selector ".deck-ticks-bar p", text: /\A1 of/
    assert_field "deck_check[minutes]", with: "13"
    assert_text "9 minutes of deck check, plus 4 in Commander."

    click_button "Save deck check"
    assert_selector "[data-deck-check=ok]", text: "13 min given to the table"
    open_check
    assert_selector "[data-deck-check-clock]", text: "0:0"
  end

  test "with the switch off the field rests and the table gets nothing; the next check starts so" do
    open_check
    find_by_id("deck_check_give_time").click
    assert_selector "input[name='deck_check[minutes]']:disabled"
    find("label", text: "Give the table time").click
    assert_selector "input[name='deck_check[minutes]']:enabled"
    click_button "Save deck check"
    assert_selector "[data-table-time-said]"

    open_check(seat: 1)
    assert_text "This table already got 5 minutes for a deck check."
    assert_selector "input[name='deck_check[minutes]']:disabled"
    click_button "Save deck check"
    assert_no_selector "[data-deck-check-save]"
    assert_no_selector "[data-table-time-said]"
    assert_equal 5, @pod.reload.extra_time
  end

  test "a save refused by the site keeps the ticks, the minutes and the switch" do
    open_check
    find("[data-deck-check-list] li", text: "Dark Ritual").click
    fill_in "deck_check[minutes]", with: "90"
    page.execute_script("document.querySelector('[data-deck-check-form]').noValidate = true")
    click_button "Save deck check"

    assert_selector "[role=alert]", text: "Type between 1 and 60 minutes."
    assert_field "deck_check[minutes]", with: "90"
    assert_selector ".deck-ticks-bar p", text: /\A1 of/
    fill_in "deck_check[minutes]", with: "9"
    find(".check-choice-problem").click
    fill_in "deck_check[body]", with: "99 cards"
    find("[data-deck-check-save]").click
    assert_selector "[data-table-time-said]", text: "Table 1: 9 min of extra time."
    assert_selector "select[name='infraction[category]']"
  end

  test "on a phone the row fits in the longest words" do
    use_phone_viewport(width: 360)
    open_check(locale: "es")
    pass(8, 0)
    boxes = page.evaluate_script(<<~JS)
      [...document.querySelectorAll("[data-table-time], [data-table-time] *")].map((el) => el.getBoundingClientRect())
        .filter((box) => box.width).map((box) => [box.left, box.right])
    JS
    assert(boxes.all? { |left, right| left >= 0 && right <= 360 }, boxes.inspect)
  end

  private

  def open_check(seat: 0, visit: true, **)
    participant = @pod.seatings[seat].event_participant
    page.visit(organizer_tournament_judge_calls_path(@event, **)) if visit
    find("[data-judge-table='1'] [data-seat-sheet][href*='#{participant.id}']").ancestor("[data-judge-seat]")
      .find("[data-seat-menu] summary").click
    find("[data-seat-menu][open] a[href*='deck_checks/new']").click
    assert_selector "[data-deck-check-form]"
  end

  # The page's clock moved on.
  def pass(minutes, seconds)
    page.execute_script("const now = Date.now; Date.now = () => now() + #{(minutes * 60) + seconds} * 1000;")
  end
end
