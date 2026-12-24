# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-13: the check-in asks at the top of the event as soon as the player opens it, and once checked in
# "Checked in" is the same soft green as "Registered" and "Decklist submitted" (words without boxes since 2026-12-24).
class CheckInPromptSystemTest < ApplicationSystemTestCase
  setup do
    @tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                          state: :registration_open)
    @tournament.update!(start_time: 2.hours.from_now, end_time: 10.hours.from_now, check_in_opens_hours_before: 3)
    @me = @tournament.event_participants.order(:created_at).first
    @me.player.user.update!(password: "password123")
  end

  def look(word)
    page.evaluate_script(<<~JS)
      (() => { const s = getComputedStyle(document.querySelector("[data-you] #{word}")); return [s.color, s.backgroundColor]; })()
    JS
  end

  test "on a phone the prompt sits at the top, checks the player in, and the word is green" do
    use_phone_viewport
    sign_in_as @me.player.user
    visit play_standings_path(@tournament.slug)
    prompt = find("[data-check-in-prompt]")
    assert_operator prompt.rect.y, :<, 140, "the prompt is the first thing under the top bar"
    assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=,
                    page.evaluate_script("document.documentElement.clientWidth")

    within("[data-check-in-prompt]") { click_button I18n.t("play.events.check_in") }
    assert_selector "[data-you] [data-checked-in]"
    assert_no_selector "[data-check-in-prompt]"
    assert_equal ["rgb(148, 201, 168)", "rgba(0, 0, 0, 0)"], look("[data-checked-in]")
    assert_equal look("[data-you-state]"), look("[data-checked-in]")
  end

  # Owner, 2026-12-10: Check in at the right end of the states' row; the words break first on a narrow phone.
  test "Check in stays at the right of the states, on one row, on a phone and a computer" do
    @me.update!(decklist: "https://moxfield.com/decks/abc123")
    sign_in_as @me.player.user
    [1280, 390, 320].each do |width|
      use_phone_viewport(width: width, height: 844) if width < 640
      visit play_event_path(@tournament.slug, locale: "pt")
      row, words, button = page.evaluate_script(<<~JS)
        ["[data-you-states]", "[data-you-states] p", "[data-you-states] button"].map((css) => {
          const r = document.querySelector(css).getBoundingClientRect(); return [r.left, r.right, (r.top + r.bottom) / 2]; })
      JS
      assert_operator words[1], :<=, button[0], "the words end before the button at #{width}"
      assert_in_delta words[2], button[2], 1, "on one row at #{width}"
      assert_in_delta row[1], button[1], 1, "at the right end at #{width}"
    end
  end

  test "the prompt can be put away for the rest of the visit" do
    sign_in_as @me.player.user
    visit play_event_path(@tournament.slug)
    find("[data-check-in-prompt-close]").click
    assert_no_selector "[data-check-in-prompt]", visible: :visible
    visit play_pairings_path(@tournament.slug)
    assert_no_selector "[data-check-in-prompt]", visible: :visible
    # The You card still has Check in.
    visit play_event_path(@tournament.slug)
    assert_selector "[data-you] form[data-check-in]"
  end

  test "on a phone My events shows the prompt under its banner and Check in comes back to the list" do
    use_phone_viewport
    sign_in_as @me.player.user
    visit my_events_path
    within("[data-check-in-prompt]") { assert_link @tournament.name }
    assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=,
                    page.evaluate_script("document.documentElement.clientWidth")
    within("[data-check-in-prompt]") { click_button I18n.t("play.events.check_in") }
    assert_current_path my_events_path
    assert_no_selector "[data-check-in-prompt]"
  end
end
