# frozen_string_literal: true

require "test_helper"

module Euro
  # Owner, 2026-12-11: the public page comes with its logo, banner, photos and texts already in place; all of it can
  # be changed afterwards and nothing that was changed is ever put back.
  class DefaultsTest < ActiveSupport::TestCase
    test "an untouched championship gets the page's content and pictures" do
      championship = Defaults.apply

      assert_equal ["Roma", "IT", "2027/28", 400], championship.values_at(:city, :country, :season, :seats)
      assert_equal [Date.new(2028, 6, 3), Date.new(2028, 6, 4)], championship.values_at(:starts_on, :ends_on)
      assert_in_delta 41.8359, championship.latitude, 0.0001
      assert_equal 3, championship.schedule.size
      assert_predicate championship.about, :present?
      assert_predicate championship.how_to_qualify, :present?
      assert_predicate championship.logo, :attached?
      assert_predicate championship.banner, :attached?
      assert_equal 9, championship.photos.count
      assert_predicate championship, :valid?
    end

    test "what was already set stays as it is" do
      championship = Championship.current
      championship.update!(city: "Lisboa", seats: 120, about: "Ours.")
      championship.photos.attach(io: Defaults::FOLDER.join("photo-1.jpg").open, filename: "mine.jpg",
                                 content_type: "image/jpeg")
      Defaults.apply

      assert_equal ["Lisboa", 120, "Ours."], championship.reload.values_at(:city, :seats, :about)
      assert_equal(["mine.jpg"], championship.photos.map { |photo| photo.filename.to_s })
      assert_equal "Palazzo dei Congressi", championship.venue
      assert_predicate championship.logo, :attached?
    end

    test "applying twice changes nothing more" do
      Defaults.apply
      assert_no_difference -> { ActiveStorage::Attachment.count } do
        assert_no_changes -> { Championship.current.updated_at } do
          Defaults.apply
        end
      end
    end

    test "coordinates already set are not replaced by half" do
      Championship.current.update!(latitude: 38.7, longitude: -9.1)
      assert_in_delta(-9.1, Defaults.apply.longitude, 0.0001)
    end
  end
end
