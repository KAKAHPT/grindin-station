# frozen_string_literal: true

require "application_system_test_case"

# The public profile in the browser: the events table shows six rows, filters by search, year and season (the
# band follows the visible rows) and the "+" opens an event's detail row.
class PlayerProfileTest < ApplicationSystemTestCase
  setup do
    @user = User.create!(name: "Rita Grind", handle: "rita", email_address: "rita@example.com", password: "password123")
    standard = circuits(:standard_circuit)
    second = Circuit.create!(name: "Second Circuit", event_organizer: event_organizers(:standard_organizer))
    [
      ["Lisbon Open", Date.new(2026, 10, 10), "Kinnan, Bonder Prodigy", standard, 1],
      ["Porto Cup", Date.new(2026, 9, 12), "Tymna the Weaver", second, 2],
      ["Braga Masters", Date.new(2026, 7, 4), "Kinnan, Bonder Prodigy", standard, 3],
      ["Faro Weekly", Date.new(2026, 5, 2), "Rograkh, Son of Rohgahh", second, 4],
      ["Coimbra Classic", Date.new(2026, 3, 7), "Kinnan, Bonder Prodigy", nil, 2],
      ["Aveiro Clash", Date.new(2025, 11, 15), "Najeela, the Blade-Blossom", standard, 1],
      ["Evora Grind", Date.new(2025, 8, 9), "Tymna the Weaver", second, 3],
      ["Setubal Showdown", Date.new(2025, 4, 5), "Sisay, Weatherlight Captain", standard, 4]
    ].each { |name, date, commander, circuit, position| finished_event(name, date, commander, circuit, position) }
  end

  test "the detail row opens with + and closes with the same button" do
    visit profile_path("rita")
    button = first("tr[data-event] button[aria-controls]")
    detail = find("##{button['aria-controls']}", visible: :all)

    button.click
    assert detail.visible?
    assert_equal "true", button["aria-expanded"]

    button.click
    assert_not detail.visible?
    assert_equal "false", button["aria-expanded"]
  end

  test "six rows, show all, year, season, details and the most played commanders of the shown rows" do
    visit profile_path("rita")

    assert_selector "tr[data-event]", count: 6
    click_button "Show all 8 events"
    assert_selector "tr[data-event]", count: 8
    assert_button "Show less"

    click_button "2025"
    assert_selector "button[data-year='2025'][aria-pressed=true].seg-on"
    assert_selector "[data-count]", text: "3 of 8 events"
    assert_selector "[data-stat=events]", text: "3"
    assert_selector "[data-commander-main]", text: /\d+ events?/
    find("select[data-season]").select("Second Circuit")
    assert_selector "[data-count]", text: "1 of 8 events"

    assert_opens_details("Evora Grind")

    assert_no_selector "[data-profile-tools] input[type=search]"
    # The band follows the shown rows: the one Evora event's commander, in 1 event.
    assert_selector "[data-commander-main]", text: /\b1 event\b/
    assert_no_selector "th", text: /commander/i
    assert_no_text "Kinnan, Bonder Prodigy"
  end

  # Owner, 2026-12-05: the search, year and season filters were near-black holes; since 2026-12-16 (owner's design)
  # they float as the site's glass pills, with a light edge.
  test "the year and season filters are glass pills with a light edge" do
    visit profile_path("rita")
    assert_selector "[data-profile-tools] select[data-season]"

    fields = page.evaluate_script(<<~JS)
      ["[data-profile-tools] .seg", "[data-profile-tools] select"]
        .map((s) => [getComputedStyle(document.querySelector(s)).backgroundColor,
                     getComputedStyle(document.querySelector(s)).boxShadow])
    JS
    fields.each do |colour, edge|
      assert_equal "rgba(30, 34, 39, 0.82)", colour, "a filter is not the glass"
      assert_includes edge, "rgba(255, 255, 255, 0.08) 0px 0px 0px 1px inset", "a filter has no light edge"
    end
  end

  test "headers sort by click and by keyboard, the active one flips, and the stripes follow the visible rows" do
    visit profile_path("rita")
    assert_selector "tr[data-event]", count: 6

    find("th[data-sort=name]").send_keys(:enter)
    assert_selector "th[data-sort=name][aria-sort=ascending]"
    assert_equal "Aveiro Clash", first("tr[data-event] a").text
    find("th[data-sort=name]").click
    assert_selector "th[data-sort=name][aria-sort=descending]"
    assert_no_selector "th[data-sort=date][aria-sort]"
    assert_equal "Setubal Showdown", first("tr[data-event] a").text

    find("th[data-sort=position]").send_keys(:space)
    assert_selector "th[data-sort=position][aria-sort=ascending]"
    assert_equal %w[1st 1st 2nd 2nd 3rd 3rd], all("tr[data-event] [data-result] b").map(&:text)
    assert_selector "tr[data-event][data-odd]", count: 3
    assert_selector "tr[data-event][data-last]", count: 1
  end

  private

  # The "+" on the event's row opens its detail row (record, seat per round) and shows "–".
  def assert_opens_details(name)
    within("tr[data-event]", text: name) { find("button[aria-controls]").click }
    within("tr[data-event-detail]", visible: :visible) do
      assert_text(/record/i) # uppercased by CSS
      assert_text "R1 · seat"
    end
    assert_selector "tr[data-event] button[aria-expanded=true] [data-sign]", text: "–"
  end

  # A finished 4-player tournament with the user (one swiss round, a draw) on `date`.
  def finished_event(name, date, commander, circuit, position)
    event = TournamentBuilder.build(players: 3, organizer: event_organizers(:standard_organizer), state: :swiss)
    me = event.event_participants.create!(player: @user.player, accepted_terms: true, commander: commander)
    event.update_columns(name: name, start_time: date.to_time.change(hour: 14), circuit_id: circuit&.id, # rubocop:disable Rails/SkipsModelValidations
                         swiss_rounds_count: 1, top_cut_size: 0)
    event.rounds.create!(type: SwissRound, number: 1)
    TournamentBuilder.play_round!(event, winners: { 1 => :draw })
    me.update_columns(final_position: position) # rubocop:disable Rails/SkipsModelValidations
    event.update_column(:state, :finished) # rubocop:disable Rails/SkipsModelValidations
  end
end
