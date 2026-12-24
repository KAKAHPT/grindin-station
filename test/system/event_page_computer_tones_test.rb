# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-07: on a computer the event page's boxes read clearly (light fields with dark text in the You box,
# a dark Organizer box, white About and Registration texts) and the sign-in pages' fields are white with black text.
class EventPageComputerTonesTest < ApplicationSystemTestCase
  WHITE = "rgb(255, 255, 255)"

  # Owner, 2026-12-07: on a computer too the You box's fields are light, almost white, with dark text and hint, and the
  # Organizer box is dark with white texts. New look (owner's pick C for decklists, 2026-12-12): the You box's fields
  # are dark (white 0.06) with white letters and a light grey hint.
  test "on a computer the You box's fields are dark with white text and the Organizer box is dark" do
    event = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                    state: :registration_open)
    event.update!(circuit: Circuit.create!(name: "National", event_organizer: event.event_organizer))
    me = event.event_participants.order(:created_at).first
    me.player.user.update!(password: "password123")
    sign_in_as(me.player.user)
    visit play_event_path(event.slug)

    assert_equal ["rgb(154, 163, 173)", "1"], page.evaluate_script(<<~JS)
      (() => { const s = getComputedStyle(document.querySelector("[data-you] input.field-input"), "::placeholder"); return [s.color, s.opacity] })()
    JS
    assert_equal ["rgba(255, 255, 255, 0.06)", WHITE], page.evaluate_script(<<~JS)
      (() => { const s = getComputedStyle(document.querySelector("[data-you] input.field-input")); return [s.backgroundColor, s.color] })()
    JS
    assert_equal "rgba(28, 32, 37, 0.8)", page.evaluate_script(
      %(getComputedStyle(document.querySelector("[data-event-organizer-card]")).backgroundColor)
    )
    assert_equal WHITE, colour_of("[data-event-organizer-card] [data-event-circuit]")
  end

  # Owner, 2026-12-08: the staff's Manage button under the You box is white with dark text (the ghost one vanished).
  test "on a phone the organizer's Manage button is white with dark text" do
    event = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                    state: :registration_open)
    user = event_organizers(:standard_organizer).user
    user.update!(password: "password123")
    use_phone_viewport
    sign_in_as(user)
    visit play_event_path(event.slug)

    assert_selector "a[data-manage-event]", text: "Manage", visible: :visible
    bg, fg = page.evaluate_script(<<~JS)
      (() => { const s = getComputedStyle(document.querySelector("a[data-manage-event]")); return [s.backgroundColor, s.color] })()
    JS
    assert bg.scan(/\d+/).first(3).map(&:to_i).all? { |c| c > 230 }, "Manage is not white: #{bg}"
    assert fg.scan(/\d+/).first(3).map(&:to_i).all? { |c| c < 60 }, "Manage's text is not dark: #{fg}"
  end

  # Owner, 2026-12-07: the sign-in card's fields white with black text (they were grey on grey). Owner on a phone,
  # 2026-12-21: now the Account page's dark glass fields with white letters (AuthGlassTest).
  test "the sign-in, sign-up and forgot password fields are dark glass with white letters" do
    [new_session_path, new_registration_path, new_password_path].each do |path|
      visit path

      assert_equal [["rgba(255, 255, 255, 0.06)", "rgb(255, 255, 255)"]], page.evaluate_script(<<~JS).uniq, path
        [...document.querySelectorAll("[data-auth-card] .field-input")].map((f) => { const s = getComputedStyle(f); return [s.backgroundColor, s.color] })
      JS
    end
  end

  # Owner, 2026-12-07: on a computer the About and Registration texts are white, About's labels and the count bold.
  test "on a computer the About and Registration texts are white, the labels and the count bold" do
    event = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                    state: :registration_open)
    visit play_event_path(event.slug)

    looks = page.evaluate_script(<<~JS)
      ["[data-about] dt", "[data-about] dd", "[data-registration] [data-counters]"].map((css) => {
        const s = getComputedStyle(document.querySelector(css)); return [s.color, s.fontWeight] })
    JS
    assert_equal [[WHITE, "700"], [WHITE, "400"], [WHITE, "700"]], looks
  end

  private

  def colour_of(css)
    assert_selector css, visible: :all
    page.evaluate_script("getComputedStyle(document.querySelector(#{css.to_json})).color")
  end
end
