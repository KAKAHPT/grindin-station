# frozen_string_literal: true

require "test_helper"

# What an event's page tells Google beyond its name, dates and place (Search Console's notice of 2026-12-25).
class SearchEnginesEventTest < ActionDispatch::IntegrationTest
  test "the event's picture has its whole address, and its offer says whether there are places and since when" do
    event = events(:medium_tournament_registration_open)
    event.cover.attach(io: file_fixture("cover1.jpg").open, filename: "cover.jpg", content_type: "image/jpeg")
    event.update_columns(price: 10, currency: 0, date_tba: false, registration_opens_at: nil, participants_range: 0...) # rubocop:disable Rails/SkipsModelValidations

    data = event_data_of(event)
    assert_match %r{\Ahttp://www\.example\.com/rails/active_storage/}, data["image"]
    assert_equal ["https://schema.org/InStock", event.created_at.iso8601],
                 data["offers"].values_at("availability", "validFrom")

    event.update_columns(participants_range: 0...1) # rubocop:disable Rails/SkipsModelValidations
    assert_predicate event.reload, :sold_out?
    assert_equal "https://schema.org/SoldOut", event_data_of(event).dig("offers", "availability")

    opens = 2.days.from_now.change(usec: 0)
    event.update_columns(registration_opens_at: opens) # rubocop:disable Rails/SkipsModelValidations
    offer = event_data_of(event)["offers"]
    assert_equal "https://schema.org/PreOrder", offer["availability"]
    assert_equal opens, Time.iso8601(offer["validFrom"])
  end

  private

  def event_data_of(event)
    get "/t/#{event.slug}"
    JSON.parse(css_select("script[type='application/ld+json']").sole.text)
  end
end
