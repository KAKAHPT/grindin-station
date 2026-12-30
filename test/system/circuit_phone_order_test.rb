# frozen_string_literal: true

require "application_system_test_case"

# A circuit's page on a phone: what it is, the next event, the organizers, the standings, then two buttons: How points
# work (a window from below) and See all events. On a computer nothing of this shows.
class CircuitPhoneOrderTest < ApplicationSystemTestCase # rubocop:disable Metrics/ClassLength
  LOCALES = %w[en pt es].freeze

  setup do
    @organizer = event_organizers(:standard_organizer)
    @circuit = Circuit.create!(name: "Northern League", event_organizer: @organizer, description: "A season of stages.")
    @stage = stage("Stage 1", 20)
    stage("Stage 2", 34)
    24.times do |i|
      player = Player.create!(key: "phone-#{i}-#{SecureRandom.hex(3)}", guest_name: "Grinder #{i}")
      @circuit.circuit_standings.create!(player: player, points: 1000 - i, events_count: 1)
    end
  end

  test "from the top: about, next event, organizers, standings, points, events, at every width and language" do
    add_partner
    [360, 390, 430].product(LOCALES).each do |width, locale|
      use_phone_viewport(width: width)
      visit circuit_path(@circuit, locale: locale)
      assert_selector "[data-circuit-phone-buttons]"
      parts = ["[data-circuit-hero]", "[data-circuit-points]", "[data-circuit-coming-phone]", "[data-circuit-partners]",
               "[data-circuit-standings]", "[data-circuit-how]", "[data-circuit-see-all-phone]"]
      tops = parts.map { |part| find(part).evaluate_script("this.getBoundingClientRect().top") }
      assert_equal tops.sort, tops, "#{width} px, #{locale}"
      assert_inside_the_screen("#{width} px, #{locale}")
    end
  end

  test "what the window and the button open is not on the page before" do
    use_phone_viewport
    visit circuit_path(@circuit)

    assert_selector "[data-circuit-standings]"
    ["[data-circuit-tiers]", "[data-circuit-rules]", "[data-circuit-next-events]",
     "[data-circuit-all-events] [data-ticket-grid]"]
      .each { |part| assert_no_selector part, visible: :visible }
    assert_text "0 of 2 events played"
  end

  test "How points work opens every tier, what counts and the ties, and closes" do
    names = ["Bronze", "Silver", "Gold", "Platinum", "The Invitational Weekend"]
    [3, 5].product([360, 390], LOCALES).each do |count, width, locale|
      tiers =
        names.last(count).map.with_index do |name, n|
          { "name" => name, "min_players" => (n * 20) + 1, "first" => 100_000, "second_to_fourth" => 50_000,
            "rest_of_cut" => 20_000 }
        end
      @circuit.update!(points_rules: Circuits::Rules::DEFAULT.merge("tiers" => tiers))
      use_phone_viewport(width: width)
      visit circuit_path(@circuit, locale: locale)
      find("[data-circuit-how]").click
      where = "#{count} tiers, #{width} px, #{locale}"
      within "dialog[data-circuit-how-window]" do
        names.last(count).each { |name| assert_text name }
        assert_text I18n.t("lists.circuits.rules.best", count: 3, locale: locale), normalize_ws: true
        assert_text I18n.t("lists.circuits.rules.ties_title", locale: locale)
        assert whole_table?, where
        find("button[aria-label]").click
      end
      assert_no_selector "dialog[data-circuit-how-window]", visible: :visible
    end
  end

  test "a phone turned on its side keeps the window, which still closes" do
    use_phone_viewport
    visit circuit_path(@circuit)
    find("[data-circuit-how]").click
    use_phone_viewport(width: 844, height: 390)

    assert_selector "dialog[data-circuit-how-window]", visible: :visible
    find("dialog[data-circuit-how-window] button[aria-label]").click
    assert_no_selector "dialog[data-circuit-how-window]", visible: :visible
  end

  test "ten players first, then all of them and back" do
    use_phone_viewport
    visit circuit_path(@circuit)
    assert_selector "[data-circuit-standings] tbody tr", count: 10, visible: :visible

    find("a[data-show-all]", visible: :visible).click
    assert_selector "[data-circuit-standings] tbody tr", count: 24, visible: :visible
    find("a[data-show-top]", text: "10", visible: :visible).click
    assert_selector "[data-circuit-standings] tbody tr", count: 10, visible: :visible
  end

  test "between ten and twenty players a phone has Show all, a computer needs none" do
    @circuit.circuit_standings.order(:points).limit(12).destroy_all
    use_phone_viewport
    visit circuit_path(@circuit)
    find("a[data-show-all]", visible: :visible).click
    assert_selector "[data-circuit-standings] tbody tr", count: 12, visible: :visible

    computer
    visit circuit_path(@circuit)
    assert_selector "[data-circuit-standings] tbody tr", count: 12, visible: :visible
    assert_no_selector "a[data-show-all]", visible: :visible
  end

  test "See all events opens the calendar and the events" do
    use_phone_viewport
    visit circuit_path(@circuit)
    find("[data-circuit-see-all-phone]").click

    assert_selector "[data-circuit-all-events] [data-ticket-grid]", visible: :visible
    assert_selector "[data-circuit-calendar] a[data-calendar-day]", visible: :visible, minimum: 1
    assert_no_selector "[data-circuit-next-events] .cx-ev", visible: :visible
    assert_inside_the_screen("events open")
  end

  test "the next event opens from anywhere on its line" do
    use_phone_viewport
    visit circuit_path(@circuit)
    find("[data-circuit-coming-phone] [data-coming-event]").click(x: 120, y: 10)

    assert_current_path(/#{@stage.slug}/)
  end

  test "a circuit with one organizer names it on the same line, once" do
    use_phone_viewport
    visit circuit_path(@circuit)

    assert_selector "[data-circuit-host]", text: @organizer.name, visible: :visible
    assert_no_selector "[data-circuit-organizer]", visible: :visible
  end

  test "a computer has none of the phone's pieces and keeps its own" do
    computer
    visit circuit_path(@circuit)

    ["[data-circuit-tiers]", "[data-circuit-rules]", "[data-circuit-next-events] .cx-ev", "[data-circuit-organizer]"]
      .each { |part| assert_selector part, visible: :visible, minimum: 1 }
    ["[data-circuit-phone-buttons]", "[data-circuit-host]", "[data-circuit-coming-phone]",
     "dialog[data-circuit-how-window]"]
      .each { |part| assert_no_selector part, visible: :visible }
  end

  private

  def stage(name, days)
    start = days.days.from_now.change(hour: 10)
    Tournament.create!(name: name, event_organizer: @organizer, circuit: @circuit, state: :registration_open,
                       start_time: start, end_time: start + 8.hours)
  end

  def add_partner
    EventStaff.create!(event: @stage, user: users(:player_one), role: "organizer")
    EventOrganizer.create!(user: users(:player_one), name: "Associação Portuguesa de Jogadores de Commander")
  end

  def computer
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride",
                                    width: 1440, height: 900, deviceScaleFactor: 1, mobile: false)
  end

  # html clips sideways, so each box is measured.
  def assert_inside_the_screen(where)
    out = page.evaluate_script(<<~JS)
      [...document.querySelectorAll("main *")].filter((el) => {
        const box = el.getBoundingClientRect();
        return box.width && el.checkVisibility() && !el.closest(".sr-only, thead, .cx-hero-art, .lp-evr-cov") && (box.right > innerWidth + 1 || box.left < -1);
      }).slice(0, 5).map((el) => el.outerHTML.slice(0, 90))
    JS
    assert_empty out, where
  end

  def whole_table?
    page.evaluate_script(<<~JS)
      (() => { const box = document.querySelector("dialog[open] .cx-tiers");
               return box.scrollWidth <= box.clientWidth + 1 && [...box.querySelectorAll("th, td")].every((el) => el.scrollWidth <= el.clientWidth + 1); })()
    JS
  end
end
