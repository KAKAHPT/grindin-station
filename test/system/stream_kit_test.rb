# frozen_string_literal: true

require "application_system_test_case"

# The Stream Kit as a person uses it: the dock in one window, the page that OBS shows in another.
class StreamKitTest < ApplicationSystemTestCase # rubocop:disable Metrics/ClassLength
  include StreamKitTestHelper

  setup do
    @owner = users(:organizer_user).tap { |user| user.update!(password: "password123") }
    @tournament = streamed_tournament
    @tournament.update!(name: "Streamed Open")
    @kit = stream_kit
    @kit.main_brand.update!(name: "Our Brand")
    @overlay = "/stream/live#t=#{@kit.overlay_token}"
  end

  test "sign in, open the event, put a table on stream, change a life and hide the graphics" do
    sign_in_to_the_dock
    click_on "Streamed Open"
    assert_selector ".hd b", text: "Streamed Open"
    click_on "Put table 1 on stream"
    assert_text "Table 1 is on stream"

    stream = open_new_window
    within_window(stream) do
      visit @overlay
      assert_selector ".plate", count: 4
      assert_selector ".gsmid"
      assert_no_selector ".plate .life"
    end

    find("[role=switch]", text: "Life on stream").click
    3.times { first(".life button", text: "−").click }
    within_window(stream) { assert_selector ".plate .life", text: "37" }

    click_on "Hide graphics"
    within_window(stream) { assert_no_selector ".plate" }
    sleep 0.5 # sooner, it is a double click
    click_on "Show graphics"
    within_window(stream) { assert_selector ".plate", count: 4 }
  end

  test "what is being typed stays when news arrives" do
    sign_in_to_the_dock
    click_on "Streamed Open"
    within(".tabs") { click_on "Casters" }
    fill_in "caster.0.name", with: "Ana Cas"
    Channel.announce_twice(@kit)

    assert_field "caster.0.name", with: "Ana Cas"
    assert_equal "caster.0.name", evaluate_script("document.activeElement.name")
  end

  test "a life total being typed stays with its player when another one changes" do
    sign_in_to_the_dock
    click_on "Streamed Open"
    click_on "Put table 1 on stream"
    find("[role=switch]", text: "Life on stream").click
    fields = -> { all("[data-life]", count: 4) }
    fields.call[2].click
    sleep 0.1
    fields.call[2].send_keys("2")
    StreamKit::Command.call(@kit.reload, "life", { id: StreamKit::Stage.of(@kit)["table"]["seats"].first, by: 8 })
    assert_field nil, with: "48"
    page.driver.browser.switch_to.active_element.send_keys("7", :tab)

    assert_equal(%w[48 40 27 40], fields.call.map(&:value))
    assert_text "Table 1 is on stream"
  end

  test "what was typed in one event does not come up in another" do
    other = streamed_tournament
    other.update!(name: "Second Open")
    sign_in_to_the_dock
    click_on "Streamed Open"
    click_on "Settings"
    fill_in "brand.name", with: "Not saved"
    within(".tabs") { click_on "Table" }
    first(".rw .who").click
    click_on "Change event"
    click_on "Second Open"

    assert_selector ".hd b", text: "Second Open"
    assert_text "Put table 1 on stream"
    click_on "Settings"
    assert_field "brand.name", with: "Our Brand"
  end

  test "the dock's language is picked in the dock and stays; a private profile has no road to show" do
    @tournament.event_participants.each { |entry| entry.player.user&.update!(visibility: "private") }
    visit "/stream/dock"
    click_on "Português"
    assert_field "login.email"
    assert_text "Entra com a tua conta"
    visit "/stream/dock"
    assert_text "Entra com a tua conta"
    click_on "English"
    assert_text "Sign in with your Grindin Station account"

    open_the_event
    click_on "Players"
    first("[data-do=pick]").click
    assert_text "Private profile: only the name, country and commander show."
    assert_selector "[data-do=showPlayer][data-screen=road]:disabled"
    find("[data-do=showPlayer][data-screen=player]").click
    assert_selector ".sc .on", text: "Player"
    visit @overlay
    assert_selector ".only .huge"
    assert_no_selector ".prank, .figs"
  end

  test "another language in Settings keeps what was typed" do
    open_the_event
    click_on "Settings"
    fill_in "brand.name", with: "Half written"
    find("[data-do=streamLanguage]", text: "Español").click
    find("[data-do=language]", text: "Português").click
    assert_text "Língua deste dock"
    assert_field "brand.name", with: "Half written"
    assert_selector "[data-do=streamLanguage].on", text: "Español"
    find("[data-do=saveBrand]").click
    assert_text "Guardado"
    assert_equal ["es", "Half written"], [live(@kit)[:lang], live(@kit)[:brand][:name]]
  end

  test "a double click is one press, and a tab opens at its top" do
    open_the_event
    command(@kit, "casters", casters: %w[Ana Bruno Carla].map { |name| { name: name, source: "camera" } })
    within(".tabs") { click_on "Casters" }
    assert_field "caster.2.name", with: "Carla"
    all("[data-do=removeCaster]")[1].double_click
    assert_no_field "caster.2.name"
    sleep 0.6
    assert_equal %w[Ana Carla], StreamKit::Stage.of(@kit.reload)["casters"].pluck("name")

    find("[data-do=hide]").double_click
    sleep 0.8
    assert_equal "cameras", StreamKit::Stage.of(@kit.reload)["screen"]
  end

  test "a player chosen and shown at once is that player" do
    open_the_event
    click_on "Players"
    first("[data-do=pick]").click
    assert_selector ".b1:enabled", text: "profile"
    id = all("[data-do=pick]")[1]["data-id"]
    page.execute_script("document.querySelectorAll('[data-do=pick]')[1].click();" \
                        "document.querySelector('[data-do=showPlayer]').click()")
    sleep 1
    stage = StreamKit::Stage.of(@kit.reload)
    assert_equal ["player", id], [stage["screen"], stage["player_id"].to_s]
  end

  test "what is typed while a brand is being saved is not lost, and a corrected logo can be chosen again" do
    open_the_event
    click_on "Settings"
    page.execute_script(<<~JS)
      const real = window.fetch
      window.fetch = async (...sent) => {
        const answer = await real(...sent)
        if (String(sent[0]).includes("/brand")) await new Promise((done) => setTimeout(done, 1200))
        return answer
      }
    JS
    fill_in "brand.name", with: "First"
    find("[data-do=saveBrand]").click
    fill_in "brand.link", with: "second.example"
    assert_text "Saved"
    assert_field "brand.link", with: "second.example"
    find("[data-do=saveBrand]").click
    assert_selector "[data-do=saveBrand]", text: "Saving"
    assert_no_selector "[data-do=saveBrand]", text: "Saving"
    assert_equal "second.example", live(@kit)[:brand][:link]

    logo = first(".file input", visible: :all)
    logo.attach_file(file_fixture("cover1.jpg"))
    assert_selector "img[src^=blob]"
    assert_equal "", logo.value
  end

  test "Organizer mode: a sponsor added does not take away what is typed in the brand" do
    sign_in_as(@owner)
    visit organizer_stream_kit_path
    fill_in "brand[starting_text]", with: "Almost there"
    fill_in "sponsor[name]", with: "Carta Rara"
    click_on I18n.t("stream_kit.site.brand.add_sponsor")

    assert_selector "[data-sponsors]", text: "Carta Rara"
    assert_field "brand[starting_text]", with: "Almost there"
    click_on I18n.t("stream_kit.dock.save")
    assert_field "brand[starting_text]", with: "Almost there"
    assert_equal "Almost there", @kit.main_brand.reload.starting_text
  end

  test "a new colour reaches the stream at once, also when nothing else on it changes" do
    command(@kit.tap { |kit| kit.update!(event: @tournament) }, "take", number: 1)
    visit @overlay
    assert_selector ".plate", count: 4

    StreamKit::SaveBrand.call(kit: @kit, attributes: { colour: "#7fa6ff" })
    assert_selector ".plate .seat", style: { color: "rgb(127, 166, 255)" }, minimum: 1
  end

  test "a name with a script in it is only a name, in the dock and on stream" do
    command(@kit.tap { |kit| kit.update!(event: @tournament) }, "take", number: 1)
    seat = live(@kit)[:table][:seats].first
    command(@kit, "edit", id: seat[:id], name: %(<img src=x onerror="document.title='hit'">))
    visit @overlay

    assert_selector ".plate", count: 4
    assert_no_selector ".plate img"
    assert_no_match(/hit/, page.title)
  end

  private

  # Something changed elsewhere, twice in a row.
  module Channel
    def self.announce_twice(kit)
      2.times { kit.reload.update!(version: kit.version + 1) && kit.announce }
      sleep 0.5
    end
  end

  def open_the_event
    sign_in_to_the_dock
    click_on "Streamed Open"
    assert_selector ".hd b", text: "Streamed Open"
  end

  def sign_in_to_the_dock
    visit "/stream/dock"
    fill_in "login.email", with: @owner.email_address
    fill_in "login.password", with: "password123"
    click_on "Sign in", exact: true
    assert_text "Which event are you streaming?"
  end
end
