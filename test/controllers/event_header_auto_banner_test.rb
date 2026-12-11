# frozen_string_literal: true

require "test_helper"

# An event without a cover shows the banner the site draws (the mosaic of card arts), never one lone stock art:
# on its page's header and in the Featured strip (owner, 2026-12-11).
class EventHeaderAutoBannerTest < ActionDispatch::IntegrationTest
  setup do
    @tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                          state: :registration_open)
    @tournament.update_columns(featured: true) # rubocop:disable Rails/SkipsModelValidations
  end

  test "the event page's header draws the automatic banner, without the name's tiles" do
    get play_event_path(@tournament.slug)

    assert_response :success
    assert_select "[data-event-header] .evhead-bg [data-auto-banner]"
    assert_select "[data-event-header] .evhead-bg .lp-evr-flaps", count: 0
    assert_select "[data-event-header] .evhead-ban", count: 0
  end

  test "with a cover the header shows the cover" do
    @tournament.cover.attach(io: file_fixture("cover1.jpg").open, filename: "cover1.jpg", content_type: "image/jpeg")

    get play_event_path(@tournament.slug)

    assert_select "[data-event-header] .evhead-ban[style*='cover1.jpg']"
    assert_select "[data-event-header] [data-auto-banner]", count: 0
  end

  test "the Featured strip draws the automatic banner for an event without a cover" do
    get events_path

    assert_select "[data-featured-event='#{@tournament.slug}'] [data-auto-banner]"
    assert_select "[data-feat-card='#{@tournament.slug}'] [data-auto-banner]"
    assert_select "[data-featured-event='#{@tournament.slug}'] > [data-feat-front] > img", count: 0
  end
end
