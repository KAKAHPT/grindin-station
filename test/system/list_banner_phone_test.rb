# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-06: on a phone the list banner (shared/_list_header: Events, Tournaments, Leagues, My events) took
# 176 px before any content. On phones it is about half as tall; on a computer it stays as it was.
class ListBannerPhoneTest < ApplicationSystemTestCase
  test "on a phone the banner of each public list is about half as tall, in the three languages" do
    use_phone_viewport(width: 375, height: 812)
    %w[en pt es].each do |locale|
      # /events has none on a phone since 2026-12-22 (events_phone_bar_test).
      [tournaments_path(locale: locale), leagues_path(locale: locale)].each do |path|
        visit path
        assert_selector "[data-list-filter]"
        assert_operator banner_height, :<=, 96, path
      end
    end
  end

  test "on a phone the My events banner is about half as tall too" do
    use_phone_viewport(width: 375, height: 812)
    sign_in_as(users(:organizer_user))
    visit my_events_path
    assert_selector "[data-my-events] [data-list-header]"
    assert_operator banner_height, :<=, 96
  end

  # Owner, 2026-12-07: on a computer too the banner was still too tall; 176 px became 132. Since 2026-12-15 a screen of
  # 1280 px and up has no banner on /events (events_computer_rows_test), so the 132 px is a tablet's.
  test "on a tablet the banner is 132 px tall" do
    page.current_window.resize_to(1024, 900)
    visit events_path
    assert_selector "[data-list-filter]"
    assert_equal 132, banner_height
  ensure
    page.current_window.resize_to(1280, 960)
  end

  private

  def banner_height
    page.evaluate_script("Math.round(document.querySelector('[data-list-header]').getBoundingClientRect().height)")
  end
end
