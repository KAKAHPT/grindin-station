# frozen_string_literal: true

require "test_helper"

# Safari on an iPhone zooms the page in when a field with text under 16 px is tapped. An iPhone gets
# maximum-scale=1 in its viewport, which stops that zoom and leaves every field at
# its own size; other phones and computers keep the plain viewport (owner, 2026-12-07).
class IphoneNoZoomTest < ActionDispatch::IntegrationTest
  IPHONE = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_1 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) " \
           "Version/18.1 Mobile/15E148 Safari/604.1"
  ANDROID = "Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) " \
            "Chrome/131.0 Mobile Safari/537.36"

  test "an iPhone's viewport stops the zoom on a tapped field, on every layout with fields" do
    tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                         state: :registration_open)
    [events_path, play_event_path(tournament.slug), root_path].each do |path|
      get path, headers: { "User-Agent" => IPHONE }
      assert_select "meta[name=viewport][content=?]", "width=device-width,initial-scale=1,maximum-scale=1"
    end
  end

  # Enlarged by a hair with two fingers, a page could be dragged aside (owner's photo, 2026-12-23).
  test "two fingers do not enlarge a page on an iPhone, and only there" do
    css = Rails.root.join("app/assets/tailwind/application.css").read
    assert_match(/@supports \(-webkit-touch-callout: none\) \{\s*html \{\s*touch-action: pan-x pan-y;/, css)
  end

  test "other phones and computers keep the plain viewport" do
    [ANDROID, "Mozilla/5.0 (Macintosh; Intel Mac OS X 15_1) AppleWebKit/605.1.15"].each do |agent|
      get events_path, headers: { "User-Agent" => agent }
      assert_select "meta[name=viewport][content=?]", "width=device-width,initial-scale=1"
    end
  end
end
