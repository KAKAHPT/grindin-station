# frozen_string_literal: true

require "test_helper"

# The circuit card, the owner's option B (2026-12-17), made plainer on 2026-12-20 (owner's option A): under the banner
# the name and organizer, the three figures, then a foot over a hairline with the leader (the champion once over) or
# the next event, no points and no box, and the state word at its right in a calm colour; the Road to Euro mark
# (logo and ×N) on the banner when the circuit's qualifiers give tickets. The same card on /circuits, /events and the
# organizer's page.
class CircuitCardBTest < ActionDispatch::IntegrationTest
  setup do
    @organizer = event_organizers(:standard_organizer)
    @circuit = circuits(:standard_circuit)
    @circuit.update!(event_organizer: @organizer)
    @card = "a.circuit-card[data-circuit='#{@circuit.id}']"
  end

  test "a running circuit shows its leader, then its state in the foot, and the Road tickets on the banner" do
    stage(start_time: 4.days.ago, state: :finished)
    stage(start_time: 6.days.from_now).update!(road_ticket_count: 4)
    stage(start_time: 9.days.from_now).update!(road_ticket_count: 2)
    @circuit.circuit_standings.create!(player: players(:player_one), points: 320.5, best_result: 200, events_count: 1,
                                       events_counted: 1, tiebreak: [1])

    get circuits_path

    assert_select "#{@card} .cc-foot [data-circuit-state=running]", text: "Running"
    assert_select "#{@card} .cc-hd [data-circuit-state]", count: 0
    assert_select "#{@card} .cc-foot [data-circuit-leader]" do
      assert_select "span", text: "Leader"
      assert_select "i", text: players(:player_one).name
      assert_select "em", count: 0
    end
    assert_no_match(/320\.5/, css_select(@card).sole.text)
    assert_select "#{@card} .cc-cov [data-road-mark] b", text: "×6"
    assert_select "#{@card} .cc-cov [data-road-mark] .sr-only", text: "6 tickets for the cEDH European Championship"
    assert_select "#{@card} [data-circuit-next]", count: 0
  end

  test "once over the first of the standings is the champion" do
    stage(start_time: 9.days.ago, state: :finished)
    @circuit.circuit_standings.create!(player: players(:player_two), points: 410, best_result: 200, events_count: 1,
                                       events_counted: 1, tiebreak: [1])

    get circuits_path

    assert_select "#{@card} [data-circuit-state=over]", text: "Over"
    assert_select "#{@card} [data-circuit-leader] span", text: "Champion"
  end

  test "without standings the strip shows the next event: when it starts, then the next one while it runs" do
    stage(start_time: Time.zone.local(Time.zone.today.year + 1, 1, 10, 10), address: "Rua Nova 4, Braga")

    get circuits_path
    assert_select "#{@card} [data-circuit-state=upcoming]", text: "Upcoming"
    assert_select "#{@card} [data-circuit-next]" do
      assert_select "span", text: "Starts"
      assert_select "i", text: "Braga · 10 Jan"
    end

    stage(start_time: 3.days.ago, state: :finished)
    get circuits_path
    assert_select "#{@card} [data-circuit-next] span", text: "Next event"
  end

  test "an event without an address is named by its own name in the strip" do
    stage(name: "Open Lisboa", start_time: Time.zone.local(Time.zone.today.year + 1, 2, 7, 10))

    get circuits_path
    assert_select "#{@card} [data-circuit-next] i", text: "Open Lisboa · 7 Feb"
  end

  test "no strip and no mark when there is nothing to say; the state still has the foot" do
    stage(start_time: 4.days.ago, state: :finished)

    get circuits_path

    assert_select @card
    assert_select "#{@card} .cc-foot [data-circuit-state=over]", text: "Over"
    assert_select "#{@card} [data-circuit-leader]", count: 0
    assert_select "#{@card} [data-circuit-next]", count: 0
    assert_select "#{@card} [data-road-mark]", count: 0
  end

  test "no Road mark while the module is off" do
    stage(start_time: 6.days.from_now).update!(road_ticket_count: 4)
    Features.switch!(:road, false)

    get circuits_path
    assert_select "#{@card} [data-road-mark]", count: 0
  end

  # Owner, 2026-12-27: on the organizer's page the figures are words and the Euro tickets are said once, on top.
  test "the same card on /events, and as a line of words on the organizer's page" do
    stage(start_time: 6.days.from_now).update!(road_ticket_count: 3)

    [events_path, organizer_profile_path(@organizer.user.handle)].each do |path|
      get path
      assert_select "#{@card} [data-circuit-state=upcoming]", { count: 1 }, path
      assert_select "#{@card} [data-circuit-next]", { count: 1 }, path
    end

    assert_select "#{@card} [data-road-mark]", count: 0
    assert_equal "1 event · season #{6.days.from_now.year}", css_select("#{@card} .cc-words").text.squish
    get events_path
    assert_select "#{@card} [data-road-mark] b", text: "×3"
  end

  test "the texts in Portuguese and Spanish" do
    stage(start_time: 4.days.ago, state: :finished)
    stage(start_time: 6.days.from_now)
    @circuit.circuit_standings.create!(player: players(:player_one), points: 9, best_result: 9, events_count: 1,
                                       events_counted: 1, tiebreak: [1])

    get circuits_path(locale: "pt")
    assert_select "#{@card} [data-circuit-state]", text: "A decorrer"
    assert_select "#{@card} [data-circuit-leader] span", text: "Líder"

    get circuits_path(locale: "es")
    assert_select "#{@card} [data-circuit-state]", text: "En curso"
    assert_select "#{@card} [data-circuit-leader] span", text: "Líder"
  end

  private

  def stage(start_time:, name: "Stage #{SecureRandom.hex(3)}", state: :registration_open, address: nil)
    Tournament.create!(name: name, event_organizer: @organizer, circuit: @circuit, state: state, address: address,
                       start_time: start_time, end_time: start_time + 8.hours)
  end
end
