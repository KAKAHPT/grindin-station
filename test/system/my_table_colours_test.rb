# frozen_string_literal: true

require "application_system_test_case"

# My table (owner, 2026-12-05): the head (round, state, table number) one tone darker than the seats' grey, no
# longer the near-black band of the pairing tables; the Open clock button below it lighter too, and a thin light
# grey line around the card.
class MyTableColoursTest < ApplicationSystemTestCase
  include SeenColour

  test "the head of My table is one tone below the seats' grey" do
    tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
    round = tournament.rounds.create!(type: SwissRound, number: 1)
    round.update!(published: true, started_at: 10.minutes.ago)
    user = round.pods.order(:number).first.seatings.order(:order).first.event_participant.player.user
    user.update!(password: "password123")

    use_phone_viewport
    sign_in_as(user)
    visit play_me_path(tournament.slug)

    head = seen("#my_table [data-table-head]")
    seats = seen("#my_table [data-table-card]")
    assert_operator head, :>=, seats - 45, "the head is still far darker than the seats"
    assert_operator head, :<=, seats - 15, "the head no longer reads as a separate band"

    # The Open clock button below the table in a lighter grey too, near the seats' grey instead of near-black.
    # The button paints a gradient over its background colour: read the gradient's top (lighter) stop.
    paint = page.evaluate_script("getComputedStyle(document.querySelector('[data-open-clock]')).backgroundImage")
    clock = paint[/rgba?\(([^)]*)\)/, 1].split(",").first(3).sum(&:to_i)
    assert_operator clock, :>=, seats - 10, "the Open clock button is still dark"

    # A thin light grey line around the whole table card.
    card = "getComputedStyle(document.querySelector('#my_table [data-table-card]'))"
    edge = page.evaluate_script("#{card}.borderTopColor")[/rgba?\(([^)]*)\)/, 1].split(",").first(3).sum(&:to_i)
    assert_operator edge, :>=, 300, "the card's edge is not light grey"
    assert_equal "1px", page.evaluate_script("#{card}.borderTopWidth")
  end
end
