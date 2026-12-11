# frozen_string_literal: true

require "application_system_test_case"

# On a phone a long event name uses the header's whole width (owner, 2026-12-11: it was squeezed into a narrow
# column because all the text kept clear of the share and save buttons), and nothing sits under those buttons.
class EventHeaderPhoneLongNameTest < ApplicationSystemTestCase
  setup do
    @tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                          state: :registration_open)
    @tournament.update!(name: "Torneio cEDH Templars x Make-A-Wish Portugal",
                        location: "Rua Prof Dr João Batista Machado Lote30 R/C LojaAB")
  end

  def box(selector)
    page.evaluate_script("(() => { const r = document.querySelector(#{selector.to_json}).getBoundingClientRect(); " \
                         "return [r.left, r.top, r.right, r.bottom]; })()")
  end

  def overlap?(one, other)
    one[0] < other[2] && other[0] < one[2] && one[1] < other[3] && other[1] < one[3]
  end

  test "the name takes the header's width and the buttons cover no text" do
    use_phone_viewport
    visit play_event_path(@tournament.slug)

    header = box("[data-event-header]")
    title = box(".evhead-title")
    assert_operator title[2] - title[0], :>=, (header[2] - header[0]) * 0.85
    lines = page.evaluate_script("Math.round(document.querySelector('.evhead-title').offsetHeight / " \
                                 "parseFloat(getComputedStyle(document.querySelector('.evhead-title')).lineHeight))")
    assert_operator lines, :<=, 3

    share = box("[data-event-header] > .share-btn")
    text = page.evaluate_script(<<~JS)
      (() => { const range = document.createRange(); const out = [];
        for (const el of document.querySelectorAll('.evhead-title, .evhead-line, .evhead-eyebrow')) {
          range.selectNodeContents(el);
          for (const r of range.getClientRects()) out.push([r.left, r.top, r.right, r.bottom]); }
        return out; })()
    JS
    assert(text.none? { |rect| overlap?(rect, share) })
    assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth")
  end
end
