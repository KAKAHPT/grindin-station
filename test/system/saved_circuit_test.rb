# frozen_string_literal: true

require "application_system_test_case"

# Save on a circuit's banner: white, then dark with a gold edge, in the same place and at the same width on both tabs.
class SavedCircuitTest < ApplicationSystemTestCase
  WHITE = "rgb(255, 255, 255)"

  setup do
    @organizer = event_organizers(:standard_organizer)
    @circuit = Circuit.create!(name: "Northern League", event_organizer: @organizer)
    @long = Circuit.create!(name: "Campeonato Nacional Português de Commander Competitivo 2027",
                            event_organizer: @organizer)
    @user = User.create!(name: "Saver", email_address: "saver@example.com", password: "password123")
    sign_in_as(@user)
  end

  test "Save turns dark with a gold edge where it stands, and turns back" do
    [nil, 390].each do |width|
      width ? use_phone_viewport(width: width, height: 844) : page.driver.browser.manage.window.resize_to(1440, 900)
      visit circuit_path(@circuit)
      before = look
      assert_equal [WHITE, WHITE], before.values_at("ground", "edge")
      find(".cx-save").click
      assert_selector ".cx-save[aria-pressed=true]", text: "Saved"
      saved = look
      assert_equal "rgb(236, 184, 84)", saved["edge"]
      assert_not_equal WHITE, saved["ground"]
      assert_equal before["box"], saved["box"]
      within("[data-circuit-views]") { click_on "Metagame" }
      assert_selector "[data-site-metagame]"
      assert_equal saved["box"], look["box"]
      find(".cx-save").click
      assert_selector ".cx-save[aria-pressed=false]", text: "Save"
    end
  end

  test "Save turns at the tap, before the site answers" do
    visit circuit_path(@circuit)
    pressed = page.evaluate_script(<<~JS)
      (() => { const button = document.querySelector(".cx-save");
               button.form.dispatchEvent(new CustomEvent("turbo:submit-start", { bubbles: true, detail: {} }));
               return button.getAttribute("aria-pressed"); })()
    JS
    assert_equal "true", pressed
  end

  test "Save, the switch and a long name never touch nor leave the screen, in the three languages" do
    [360, 390, 700, 768, 1024, 1440].product(%w[en pt es]).each do |width, locale|
      use_phone_viewport(width: width, height: 844)
      visit circuit_path(@long, locale: locale)
      boxes = page.evaluate_script(<<~JS)
        [".cx-name h1", ".cx-save", "[data-circuit-views]"].map((s) => {
          const b = document.querySelector(s).getBoundingClientRect(); return [b.left, b.top, b.right, b.bottom]; })
      JS
      boxes.combination(2) { |one, other| assert apart?(one, other), "#{width} #{locale}: #{boxes}" }
      assert(boxes.all? { |left, _, right, _| left >= 0 && right <= width }, "#{width} #{locale}: #{boxes}")
    end
  end

  test "a saved circuit opens from anywhere on its line in My events" do
    [@circuit, @long].each { |circuit| SavedCircuit.create!(user: @user, circuit: circuit) }
    [360, 1024].product(%w[en es]).each do |width, locale|
      use_phone_viewport(width: width, height: 844)
      visit my_events_path(show: "saved", locale: locale)
      assert_selector "[data-saved-circuit]", count: 2
      assert_equal 0, page.evaluate_script(<<~JS), "#{width} #{locale}: something past the screen or cut"
        [...document.querySelectorAll("[data-saved-circuit], [data-saved-circuit] *")].filter((el) => {
          const b = el.getBoundingClientRect(); return b.left < 0 || b.right > innerWidth; }).length
      JS
    end
    find("[data-saved-circuit='#{@circuit.id}']").click(x: 100, y: 10)
    assert_current_path(/#{circuit_path(@circuit)}/)
  end

  private

  def look
    page.evaluate_script(<<~JS)
      (() => { const b = document.querySelector(".cx-save"), s = getComputedStyle(b), r = b.getBoundingClientRect();
               return { ground: s.backgroundColor, edge: s.borderTopColor,
                        box: [r.left, r.top + scrollY, r.width, r.height].map(Math.round) }; })()
    JS
  end

  def apart?(one, other)
    one[2] <= other[0] + 1 || other[2] <= one[0] + 1 || one[3] <= other[1] + 1 || other[3] <= one[1] + 1
  end
end
