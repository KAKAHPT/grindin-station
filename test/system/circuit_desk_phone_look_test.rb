# frozen_string_literal: true

require "application_system_test_case"

# The organizer's circuit page on a phone: the Menu button opens its pages one at a time, nothing leaves the screen,
# an event's menu comes up from the bottom. On a computer every section shows, with the bar of shortcuts.
class CircuitDeskPhoneLookTest < ApplicationSystemTestCase # rubocop:disable Metrics/ClassLength
  LOOK = <<~JS
    (() => {
      const width = document.documentElement.clientWidth, seen = (el) => el.checkVisibility() && el.getBoundingClientRect().width > 1;
      const all = [...document.querySelectorAll(".co-hero-in *, .lg-tabs *, .co-sec *")].filter(seen);
      return {
        sections: [...document.querySelectorAll(".co-sec")].filter(seen).map((el) => el.id),
        out: all.filter((el) => { const r = el.getBoundingClientRect(); return r.right > width + 0.5 || r.left < -0.5; })
          .map((el) => `${el.tagName}.${el.className.baseVal ?? el.className}`),
        bar: seen(document.querySelector(".co-jump")), menu: seen(document.querySelector(".lg-tabs"))
      };
    })()
  JS

  TABS = %w[events requests points final standings settings].freeze

  setup do
    @organizer = event_organizers(:standard_organizer)
    @circuit = circuits(:standard_circuit)
    @circuit.update!(event_organizer: @organizer, name: "Circuito Nacional de Commander Competitivo")
    @final = made("The Final of the Northern Circuit", 60.days.from_now, circuit: nil)
    @circuit.update!(ending: "final", final_event: @final, final_spots: 4)
    @played = made("Campeonato Nacional de Inverno por Equipas de Vila Nova", 10.days.ago)
    @played.update_columns(state: Tournament.states.fetch("finished")) # rubocop:disable Rails/SkipsModelValidations
    made("Next", 20.days.from_now)
    @circuit.circuit_standings.destroy_all
    Player.order(:id).limit(3).each_with_index do |player, i|
      CircuitStanding.create!(circuit: @circuit, player: player, points: 1051 - i, events_count: 5, events_counted: 3)
    end
    sign_in_as(users(:organizer_user))
  end

  def made(name, start, circuit: @circuit)
    Tournament.create!(name: name, event_organizer: @organizer, circuit: circuit, state: :registration_open,
                       start_time: start, end_time: start + 8.hours)
  end

  test "each page fits a phone, one at a time, in every language" do
    [[390, :en], [360, :pt], [360, :es]].each do |width, locale|
      use_phone_viewport(width: width, height: 780)
      TABS.each do |tab|
        visit organizer_circuit_path(@circuit, tab: tab, locale: locale)
        assert_selector ".lg-tabs .tabs-drawer-btn"
        look = page.evaluate_script(LOOK)
        assert_equal [["circuit-#{tab}"], [], false, true], look.values_at("sections", "out", "bar", "menu"),
                     "#{tab}, #{width} px, #{locale}"
      end
    end
  end

  test "the menus: Actions inside the screen, a page picked from Menu, an event's sheet with its switch" do
    use_phone_viewport(width: 360, height: 780)
    visit organizer_circuit_path(@circuit)

    find("[data-hero-menu] > summary", visible: :visible).click
    find("[data-phone-add-existing] > summary").click
    assert_selector ".co-phone [data-addable-event]"
    assert_empty page.evaluate_script(LOOK)["out"]
    find("[data-phone-add-existing] > summary").click
    find("[data-hero-menu] > summary", visible: :visible).click

    within("[data-circuit-row='#{@played.id}']") do
      find("summary").click
      find("[role=menuitemcheckbox]").click
    end
    assert_selector "[data-flash=notice]"
    assert_predicate @played.reload, :split_final
    find("[data-circuit-row='#{@played.id}'] summary").click
    assert_selector "[role=menuitemcheckbox][aria-checked=true]"
    find("[data-circuit-row='#{@played.id}'] .seat-menu-head").click
    page.driver.browser.action.send_keys(:escape).perform

    find(".lg-tabs .tabs-drawer-btn").click
    click_link "Points"
    assert_selector "[data-tabs-drawer-here]", text: "Points"
    assert_equal ["circuit-points"], page.evaluate_script(LOOK)["sections"]
  end

  test "a circuit with no events: the whole Actions menu can be reached" do
    empty = Circuit.create!(name: "Novo", event_organizer: @organizer)
    use_phone_viewport(width: 390, height: 844)
    visit organizer_circuit_path(empty)
    find("[data-hero-menu] > summary", visible: :visible).click
    find("[data-phone-add-existing] > summary").click
    assert_selector ".co-phone [data-addable-event]"
    assert_empty page.evaluate_script(<<~JS), "covered or cut"
      [...document.querySelectorAll(".co-phone .hero-menu-panel :is(a, button, summary)")].filter((el) => {
        el.scrollIntoView({ block: "center" });
        const r = el.getBoundingClientRect(), seen = document.elementFromPoint(r.left + r.width / 2, r.top + r.height / 2);
        return !(seen && (el.contains(seen) || seen.contains(el)));
      }).map((el) => el.textContent.trim())
    JS
  end

  test "a page picked from Menu opens at its start after a Remove that was not confirmed" do
    12.times { |i| made("Stage #{i}", (30 + i).days.from_now) }
    use_phone_viewport(width: 390, height: 700)
    visit organizer_circuit_path(@circuit)
    row = "[data-circuit-row='#{@played.id}']"
    page.execute_script("document.querySelector(\"#{row}\").scrollIntoView({ block: 'center' })")
    find("#{row} summary").click
    dismiss_confirm { find("#{row} .ce-out").click }
    find("#{row} .seat-menu-head").click if page.has_selector?("#{row} details[open]", wait: 0)
    page.driver.browser.action.send_keys(:escape).perform
    find(".lg-tabs .tabs-drawer-btn").click
    click_link "Points"
    assert_selector "[data-tabs-drawer-here]", text: "Points"
    sleep 0.3
    top = page.evaluate_script("document.querySelector('#circuit-points').getBoundingClientRect().top")
    assert_operator top, :>, 60
  end

  test "a computer keeps every section, the bar of shortcuts and the tickets" do
    page.driver.browser.manage.window.resize_to(1280, 900)
    visit organizer_circuit_path(@circuit, tab: "points")

    look = page.evaluate_script(LOOK)
    assert_equal TABS.map { |tab| "circuit-#{tab}" }.sort, look["sections"].sort
    assert_equal [true, false], look.values_at("bar", "menu")
    assert_selector "[data-circuit-event]", count: 2
    assert_no_selector "[data-circuit-row]"
  end
end
