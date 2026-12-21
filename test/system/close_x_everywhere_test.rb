# frozen_string_literal: true

require "application_system_test_case"

# Owner on a phone, 2026-12-21: the Player path's plain white × (no circle, no box, no word) is the close of every
# window and panel on the site: share, the rankings' How is it calculated, the filters' drawer, a circuit's player
# panel, Organizer mode's menu, the Judge Center's tools, the deck's cards view, the check-in prompt and the
# organizer pop-ups. Every one carries .close-x.
class CloseXEverywhereTest < ApplicationSystemTestCase
  LOOK = <<~JS
    (() => { const el = [...document.querySelectorAll(arguments[0])].find((e) => e.offsetParent);
             const s = getComputedStyle(el), svg = el.querySelector("svg");
             return { cls: el.classList.contains("close-x"), bg: s.backgroundColor, color: s.color, w: s.width,
                      h: s.height, border: s.borderTopWidth, shadow: s.boxShadow,
                      svg: svg && getComputedStyle(svg).width,
                      text: [...el.childNodes].filter((n) => n.nodeType === 3 || !n.matches(".sr-only, svg")).map((n) => n.textContent).join("").trim() }; })()
  JS

  test "share, rankings and the filters' drawer close with the plain white x" do
    tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
    visit play_event_path(tournament.slug)
    first("[data-share-button]").click
    assert_selector "dialog[data-share-dialog][open]"
    assert_plain_x "[data-share-close]"

    visit rankings_path(tab: "points")
    first("[data-note] button[data-action='dialog#open']").click
    assert_selector "dialog.rk-dialog[open]"
    assert_plain_x "dialog.rk-dialog[open] button[data-action='dialog#close']"

    visit events_path
    find("[data-filter-fold-toggle]").click
    assert_plain_x "[data-filter-fold-close]"
  end

  test "Organizer mode's phone menu closes with the plain white x" do
    use_phone_viewport
    sign_in_as(users(:organizer_user))
    visit organizer_root_path
    find("[data-organizer-menu-tab]").click
    assert_plain_x "[data-organizer-menu-close]"
  end

  private

  def assert_plain_x(css)
    assert_selector css
    look = page.evaluate_script(LOOK, css)
    assert look["cls"], "#{css} carries .close-x"
    assert_equal ["rgba(0, 0, 0, 0)", "rgb(255, 255, 255)", "0px", "none"],
                 look.values_at("bg", "color", "border", "shadow"), css
    assert_equal %w[36px 36px 20px], look.values_at("w", "h", "svg"), css
    assert_equal "", look["text"], "#{css} shows only the ×"
  end
end
