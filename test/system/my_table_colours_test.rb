# frozen_string_literal: true

require "application_system_test_case"

# My table (owner, 2026-12-05; new look option A, 2026-12-12): the pods' graphite card, the head (round, state,
# table number) set off by a thin line instead of a band, the Open clock button below it in a lighter grey, and a
# thin light line around the card.
class MyTableColoursTest < ApplicationSystemTestCase
  include SeenColour

  test "the head of My table sits over a thin line, the card has a light edge" do
    tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
    round = tournament.rounds.create!(type: SwissRound, number: 1)
    round.update!(published: true, started_at: 10.minutes.ago)
    user = round.pods.order(:number).first.seatings.order(:order).first.event_participant.player.user
    user.update!(password: "password123")

    use_phone_viewport
    sign_in_as(user)
    visit play_me_path(tournament.slug)

    head = "getComputedStyle(document.querySelector('#my_table [data-table-head]'))"
    assert_equal "rgba(255, 255, 255, 0.16)", page.evaluate_script("#{head}.borderBottomColor")
    seats = seen("#my_table [data-table-card]")

    # The Open clock button below the table in a lighter grey too, near the seats' grey instead of near-black.
    # The button paints a gradient over its background colour: read the gradient's top (lighter) stop.
    paint = page.evaluate_script("getComputedStyle(document.querySelector('[data-open-clock]')).backgroundImage")
    clock = paint[/rgba?\(([^)]*)\)/, 1].split(",").first(3).sum(&:to_i)
    assert_operator clock, :>=, seats - 10, "the Open clock button is still dark"

    # A thin light line around the whole table card (an inset shadow of 1 px).
    card = "getComputedStyle(document.querySelector('#my_table [data-table-card]'))"
    assert_match(/rgba\(255, 255, 255, 0\.\d+\) 0px 0px 0px 1px inset/, page.evaluate_script("#{card}.boxShadow"))
  end

  test "Call a judge is a small muted orange button in the middle, well below Open clock" do
    tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
    round = tournament.rounds.create!(type: SwissRound, number: 1)
    round.update!(published: true, started_at: 10.minutes.ago)
    user = round.pods.order(:number).first.seatings.order(:order).first.event_participant.player.user
    user.update!(password: "password123")

    use_phone_viewport
    sign_in_as(user)
    visit play_me_path(tournament.slug)

    box = page.evaluate_script(<<~JS)
      [document.querySelector("button[data-call-judge]:not(.lcx-judge)").getBoundingClientRect().toJSON(),
       document.querySelector("#my_table").getBoundingClientRect().toJSON()]
    JS
    button, column = box
    assert_operator button["width"], :<=, column["width"] * 0.6, "Call a judge still spans the whole column"
    assert_in_delta button["left"] - column["left"], column["right"] - button["right"], 2, "Call a judge is not centred"
    clock = page.evaluate_script("document.querySelector('[data-open-clock]').getBoundingClientRect().bottom")
    assert_operator button["top"] - clock, :>=, 40, "Call a judge sits too close to Open clock"

    # Computed colours come as rgb(a) or, for Tailwind's opacity steps, as color(srgb r g b / a) in 0..1.
    paint = page.evaluate_script("getComputedStyle(document.querySelector('button[data-call-judge]:not(.lcx-judge)'))" \
                                 ".backgroundColor")
    numbers = paint.scan(/[\d.]+/).map(&:to_f)
    red, green, blue = paint.start_with?("color(") ? numbers.first(3).map { |v| v * 255 } : numbers.first(3)
    alpha = numbers[3] || 1
    assert red > 200 && red > green && green > blue, "Call a judge has no orange background (#{paint})"
    assert_operator alpha, :<=, 0.7, "Call a judge is a loud solid orange (#{paint})"
  end
end
