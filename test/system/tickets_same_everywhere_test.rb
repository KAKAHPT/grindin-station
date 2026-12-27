# frozen_string_literal: true

require "application_system_test_case"

# An event ticket looks the same wherever it is (owner, 2026-12-23: a circuit's events still had the old lighter grey
# and larger tickets), with the smaller text picked the same day.
class TicketsSameEverywhereTest < ApplicationSystemTestCase
  LOOK = <<~JS
    (() => { const t = [...document.querySelectorAll(".lp-evr-c")].find((ticket) => ticket.offsetWidth);
             const of = (sel, what) => { const el = sel ? t.querySelector(sel) : t; return el && getComputedStyle(el)[what]; };
             return { ground: of("", "backgroundColor"), radius: of("", "borderRadius"), shadow: of("", "boxShadow"),
                      shade: of(".lp-evr-shade", "backgroundImage"), width: t.offsetWidth,
                      text: [".lp-evr-t", ".lp-evr-m", ".lp-evr-org", "[data-ticket-city]", "[data-ticket-date]",
                             "[data-ticket-count]", "[data-ticket-count] b"].map((sel) => of(sel, "fontSize")) }; })()
  JS
  TEXT = %w[20px 12px 13px 14px 13px 13px 14px].freeze
  ROW = <<~JS
    (() => { const s = getComputedStyle([...document.querySelectorAll(".ev-row")].find((row) => row.offsetWidth));
             return [s.backgroundColor, s.borderRadius, s.boxShadow]; })()
  JS

  setup do
    @organizer = event_organizers(:standard_organizer)
    @circuit = Circuit.create!(name: "Same Look Circuit", event_organizer: @organizer)
    @player = User.create!(name: "Same Look", email_address: "same-look@example.com", password: "password123")
    @tournament = TournamentBuilder.build(players: 4, organizer: @organizer, state: :registration_open)
    @league = League.create!(name: "Same Look League", state: :registration_open, event_organizer: @organizer,
                             start_time: 5.days.from_now, end_time: 40.days.from_now)
    [@tournament, @league].each { |event| event.update!(circuit: @circuit, address: "Rua 1, Lisboa", country: "PT") }
    Registrations::Enroll.call(event: @tournament, player: @player.player)
  end

  test "on a computer and on a phone every page draws the same ticket" do
    sign_in_as @player
    [[1440, 900], [390, 844]].each do |width, height|
      use_phone_viewport(width: width, height: height)
      looks = places(width).index_with { |place| look(place) }
      widths = looks.transform_values { |seen| seen.delete("width") }
      assert_operator widths.values.minmax.reduce(:-).abs, :<=, 30, widths.inspect
      # Only the organizer's own page leaves their name out of the ticket (owner, 2026-12-27).
      own = looks[own_page]
      own["text"][2] = TEXT[2] if own && own["text"][2].nil?
      expected = looks.values.first
      assert_equal TEXT.join(" "), expected["text"].join(" "), "at #{width} px"
      looks.each { |place, seen| assert seen == expected, "#{place} at #{width} px: #{seen.to_a - expected.to_a}" }
    end
  end

  test "the name, its line, the organizer, the city and the date start on one line (owner, 2026-12-24)" do
    use_phone_viewport
    sign_in_as @player
    lines = [".lp-evr-t", ".lp-evr-m", ".lp-evr-org", "[data-ticket-city]", "[data-ticket-date]"]
    [[events_path, lines], [my_events_path(view: "grid"), [*lines, "[data-my-starts]"]]].each do |place, selectors|
      visit place
      assert_selector ".lp-evr-c"
      lefts = page.evaluate_script(<<~JS)
        (() => { const t = [...document.querySelectorAll(".lp-evr-c")].find((ticket) => ticket.offsetWidth);
                 return #{selectors.to_json}.map((sel) => t.querySelector(sel).getBoundingClientRect().left); })()
      JS
      assert_equal 1, lefts.uniq.size, "#{place}: #{lefts.inspect}"
    end
  end

  test "a list row looks the same on the events page and in a circuit" do
    use_phone_viewport(width: 1440, height: 900)
    rows =
      [events_path(view: "list"), circuit_path(@circuit, view: "list")].map do |place|
        visit place
        assert_selector ".ev-row"
        page.evaluate_script(ROW)
      end
    assert_equal 1, rows.uniq.size, rows.inspect
  end

  private

  # The organizer's page has a short list instead of tickets on a phone.
  def places(width)
    grids = %i[events_path upcoming_events_path my_events_path].map { |path| public_send(path, view: "grid") }
    grids += [circuit_path(@circuit, view: "grid"), tournaments_path, leagues_path]
    grids << own_page if width > 640
    grids
  end

  def own_page = organizer_profile_path(@organizer.user.handle, view: "grid")

  def look(place)
    visit place
    assert_selector ".lp-evr-c"
    page.evaluate_script(LOOK)
  end
end
