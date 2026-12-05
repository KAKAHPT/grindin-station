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
end
