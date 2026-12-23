# frozen_string_literal: true

require "application_system_test_case"

# Owner on staging, 2026-12-12 (iPhone): the event header's share button (and the bookmark beside it) sat over the
# last line of a long name ("Torneio de Teste 80 · Pairings"). On a phone the two buttons are in the top-right
# corner (2026-12-23), never over the name or the eyebrow.
class EventHeaderButtonsPhoneTest < ApplicationSystemTestCase
  setup do
    @tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer),
                                          state: :registration_open)
  end

  [390, 360].each do |width|
    test "at #{width} px the buttons keep off a long name on the tournament pages" do
      @tournament.update!(name: "Torneio de Teste 80 com um nome comprido")
      use_phone_viewport(width: width, height: 844)
      [play_pairings_path(@tournament.slug), play_event_path(@tournament.slug),
       play_standings_path(@tournament.slug)].each do |path|
        visit path
        assert_clear_of_text path
      end
    end
  end

  test "a short name keeps the buttons off it too" do
    @tournament.update!(name: "Torneio de Teste 80")
    use_phone_viewport(width: 390, height: 844)
    visit play_pairings_path(@tournament.slug)
    assert_clear_of_text "pairings, short name"
  end

  test "on a league page the buttons keep off a long name" do
    league = LeagueBuilder.build(players: 5, organizer: users(:organizer_user).event_organizer)
    league.update!(name: "Liga de Teste com um nome bastante comprido")
    use_phone_viewport(width: 390, height: 844)
    visit league_path(league, tab: "about")
    assert_clear_of_text "league"
  end

  private

  # Neither button overlaps the title or the eyebrow, and the page does not scroll sideways.
  def assert_clear_of_text(where) # rubocop:disable Metrics/MethodLength
    hits = page.evaluate_script(<<~JS)
      (() => {
        const head = document.querySelector("[data-event-header]");
        const boxes = [...head.querySelectorAll(":scope > .share-btn, :scope > .save-at-head")]
          .map((el) => el.getBoundingClientRect());
        const texts = [...head.querySelectorAll(".evhead-title, .evhead-eyebrow")];
        const cross = (a, b) => a.left < b.right && b.left < a.right && a.top < b.bottom && b.top < a.bottom;
        const hits = [];
        texts.forEach((el) => {
          const range = document.createRange();
          range.selectNodeContents(el);
          [...range.getClientRects()].forEach((line) => {
            boxes.forEach((box) => { if (cross(line, box)) hits.push(el.className + ": " + el.textContent.trim()); });
          });
        });
        return { hits, buttons: boxes.length, wide: document.documentElement.scrollWidth > window.innerWidth };
      })()
    JS
    assert_equal 2, hits["buttons"], "#{where}: share and bookmark are in the header"
    assert_empty hits["hits"], "#{where}: a button sits over the text"
    assert_not hits["wide"], "#{where}: the page scrolls sideways"
  end
end
