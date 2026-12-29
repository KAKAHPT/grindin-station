# frozen_string_literal: true

require "application_system_test_case"

# On a phone a long event name uses the header's whole width (it was squeezed into a narrow
# column).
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

  test "the name takes the header's width" do
    use_phone_viewport
    visit play_event_path(@tournament.slug)

    header = box("[data-event-header]")
    title = box(".evhead-title")
    assert_operator title[2] - title[0], :>=, (header[2] - header[0]) * 0.85
    lines = page.evaluate_script("Math.round(document.querySelector('.evhead-title').offsetHeight / " \
                                 "parseFloat(getComputedStyle(document.querySelector('.evhead-title')).lineHeight))")
    assert_operator lines, :<=, 3

    assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth")
  end
end
