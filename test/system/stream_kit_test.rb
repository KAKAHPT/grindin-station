# frozen_string_literal: true

require "application_system_test_case"

# The Stream Kit as a person uses it: the dock in one window, the page that OBS shows in another.
class StreamKitTest < ApplicationSystemTestCase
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

  def sign_in_to_the_dock
    visit "/stream/dock"
    fill_in "login.email", with: @owner.email_address
    fill_in "login.password", with: "password123"
    click_on "Sign in", exact: true
    assert_text "Which event are you streaming?"
  end
end
