# frozen_string_literal: true

require "application_system_test_case"

# The new look must not cover the pictures people uploaded (owner on staging, 2026-12-12): the organizer's banner on
# their page and on /organizers, the circuit cards' banner (framed inside the card since the owner's option B,
# 2026-12-17, with a light shade at its foot only), and a circuit's Next events boxes in the /events featured look.
class NewLookBannersTest < ApplicationSystemTestCase
  LIST_CARD = "rgb(30, 34, 39)"
  GLASS = "rgba(30, 34, 39, 0.82)"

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

  test "a circuit card's banner shows whole, framed inside the glass card, on every list" do
    attach(@circuit, "cover2.jpg")
    Tournament.create!(name: "Stage 2", event_organizer: @organizer, circuit: @circuit, state: :registration_open,
                       start_time: 2.weeks.from_now, end_time: 2.weeks.from_now + 8.hours)

    [organizer_profile_path(@organizer.user.handle), events_path, circuits_path].each do |path|
      visit path
      assert_selector ".circuit-card[data-circuit-banner] .cc-ban"
      assert_includes style_of(".circuit-card .cc-ban", "backgroundImage"), "url(", path
      assert_equal GLASS, style_of(".circuit-card", "backgroundColor"), "#{path}: the card is not the glass"
      shade = after_style(".circuit-card .cc-cov", "backgroundImage")
      assert_includes shade, "rgba(20, 23, 27, 0) 45%", "#{path}: the shade covers more than the banner's foot"
      assert_equal "isolate", style_of(".circuit-card .cc-cov", "isolation"),
                   "#{path}: the zoomed banner may leave its frame"
      assert_includes style_of(".circuit-card", "boxShadow"), "inset", "#{path}: the card has no edge"
    end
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
