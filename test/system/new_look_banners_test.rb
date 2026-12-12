# frozen_string_literal: true

require "application_system_test_case"

# The new look must not cover the pictures people uploaded (owner on staging, 2026-12-12): the organizer's banner on
# their page and on /organizers, the circuit cards' banner fading into the card's own colour, and a circuit's Next
# events boxes in the /events featured look.
class NewLookBannersTest < ApplicationSystemTestCase
  LIST_CARD = "rgb(30, 34, 39)"

  setup do
    @organizer = event_organizers(:standard_organizer)
    @circuit = circuits(:standard_circuit)
    @circuit.update!(event_organizer: @organizer)
    page.driver.browser.manage.window.resize_to(1280, 900)
  end

  test "the organizer's banner shows behind their page's header and on their /organizers card" do
    attach(@organizer, "cover1.jpg")

    visit organizer_profile_path(@organizer.user.handle)
    assert_selector "body[data-look=list] [data-organizer-header][data-organizer-banner]"
    assert_includes style_of("[data-organizer-header]", "backgroundImage"), "url("

    visit organizers_path
    assert_includes style_of("li[data-organizer-banner]", "backgroundImage"), "url("
  end

  test "a circuit card's banner fades into the card's own dark, on the organizer page and on /events" do
    attach(@circuit, "cover2.jpg")
    Tournament.create!(name: "Stage 2", event_organizer: @organizer, circuit: @circuit, state: :registration_open,
                       start_time: 2.weeks.from_now, end_time: 2.weeks.from_now + 8.hours)

    [organizer_profile_path(@organizer.user.handle), events_path].each do |path|
      visit path
      assert_selector ".circuit-card[data-circuit-banner] .cc-ban"
      fade = after_style(".circuit-card .cc-cov", "backgroundImage")
      assert fade.end_with?("#{LIST_CARD})"), "#{path}: the fade ends in #{fade}, not the card's dark"
      assert_equal "isolate", style_of(".circuit-card .cc-cov", "isolation"),
                   "#{path}: the zoomed banner may leave the card"
      edge = after_style(".circuit-card", "boxShadow")
      assert_includes edge, "inset", "#{path}: the card's edge is drawn under the banner"
    end
  end

  test "/circuits keeps its grey cards, the banner fading into that grey (owner: no box change there)" do
    attach(@circuit, "cover2.jpg")
    visit circuits_path
    assert_selector "body[data-look=circuit] .circuit-card[data-circuit-banner]"
    assert_equal "rgb(63, 69, 77)", style_of(".circuit-card", "backgroundColor")
    fade = after_style(".circuit-card .cc-cov", "backgroundImage")
    assert fade.end_with?("rgb(63, 69, 77))"), fade
  end

  test "a circuit's Next events boxes wear the /events featured look" do
    Tournament.create!(name: "Stage 2", event_organizer: @organizer, circuit: @circuit, state: :registration_open,
                       start_time: 2.weeks.from_now, end_time: 2.weeks.from_now + 8.hours)

    visit circuit_path(@circuit)
    assert_selector "body[data-look=circuit] [data-circuit-coming] .feat-card"
    assert_equal LIST_CARD, style_of("[data-circuit-coming] .feat-card", "backgroundColor")
    fade = after_style("[data-circuit-coming] .feat-card-art", "backgroundImage")
    assert_includes fade, LIST_CARD
  end

  private

  def attach(record, file)
    record.banner.attach(io: Rails.root.join("test/fixtures/files", file).open, filename: file,
                         content_type: "image/jpeg")
  end

  def after_style(selector, property)
    page.evaluate_script("getComputedStyle(document.querySelector(#{selector.to_json}), '::after').#{property}")
  end

  def style_of(selector, property)
    page.evaluate_script("getComputedStyle(document.querySelector(#{selector.to_json})).#{property}")
  end
end
