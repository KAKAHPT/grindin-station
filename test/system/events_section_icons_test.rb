# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-05: on /events each section title starts with a small drawn symbol in its own colour (Featured a
# star, Upcoming events an hourglass, Tournaments crossed swords, Leagues a fan of cards), and Featured is white.
class EventsSectionIconsTest < ApplicationSystemTestCase
  setup do
    starts = 2.days.from_now
    event = Tournament.create!(name: "Star", event_organizer: event_organizers(:standard_organizer), state: :draft,
                               start_time: starts, end_time: starts + 1.day)
    event.update_columns(state: Tournament.states[:registration_open], featured: true) # rubocop:disable Rails/SkipsModelValidations
  end

  test "each section title starts with its symbol and Featured is white" do
    visit events_path

    { "featured" => I18n.t("events.featured"), "next_up" => I18n.t("lists.next_up") }.each do |kind, title|
      heading = find("h2", text: /\A#{Regexp.escape(title)}\z/i, match: :first) # Featured shows in capitals
      assert heading.has_css?("[data-section-icon='#{kind}'] svg"), "#{title} starts with its symbol"
    end
    featured = find("[data-featured-strip] h2")
    assert_equal "rgb(238, 240, 242)", featured.evaluate_script("getComputedStyle(this).color")
    colour = find("[data-section-icon='featured']").evaluate_script("getComputedStyle(this).color")
    assert_not_equal "rgb(238, 240, 242)", colour, "the symbol has its own colour"
  end

  # Owner on a phone, 2026-12-15: the symbols without their square, as on a computer since #495.
  test "on a phone the section symbols stand alone, without a square" do
    use_phone_viewport
    visit events_path
    %w[featured next_up].each do |kind|
      look = find("[data-section-icon='#{kind}']").evaluate_script(<<~JS)
        (() => { const s = getComputedStyle(this);
                 return [s.backgroundColor, s.borderTopWidth, s.color]; })()
      JS
      assert_equal ["rgba(0, 0, 0, 0)", "0px"], look.first(2), "#{kind} has no square"
      assert_not_equal "rgb(238, 240, 242)", look.last, "#{kind} keeps its own colour"
    end
  end
end
