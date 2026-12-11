# frozen_string_literal: true

require "test_helper"

module Eurostaff
  class PageControllerTest < ActionDispatch::IntegrationTest
    include EuroStaff

    setup do
      euro_final_to(users(:player_one))
      euro_country_to(users(:player_two), country: "ES")
      @championship = Euro::Championship.current
    end

    def save(**attributes)
      patch eurostaff_page_path, params: { championship: attributes }
    end

    def picture(bytes = nil)
      body = file_fixture("cover1.jpg").binread
      body += "\0" * (bytes - body.bytesize) if bytes
      Rack::Test::UploadedFile.new(StringIO.new(body), "image/jpeg", true, original_filename: "p.jpg")
    end

    test "a country TO has no public page editor" do
      euro_sign_in users(:player_two)

      get eurostaff_page_path
      assert_response :not_found
      save(name: "Mine")
      assert_response :not_found
      get eurostaff_root_path
      assert_select "[data-euro-side] a[href='#{eurostaff_page_path}']", count: 0
    end

    test "the Final TO edits the texts, the dates and the schedule, audited" do
      euro_sign_in users(:player_one)
      get eurostaff_page_path
      assert_response :success
      assert_select "[data-euro-side] a[href='#{eurostaff_page_path}'].on"

      save(name: "cEDH European Championship", season: "2027/28", city: "Roma", country: "IT", venue: "Palazzo",
           address: "Via Roma 1", latitude: "41.9", longitude: "12.5", starts_on: "2028-06-03", ends_on: "2028-06-04",
           how_to_qualify: "Win a ticket.", about: "The Final.",
           schedule: [{ day: "2028-06-04", title: "Day 2", lines: "10:00 Top cut" },
                      { day: "2028-06-03", title: "Day 1", lines: "09:00 Doors\r\n10:00 Round 1\r\n" },
                      { day: "", title: "", lines: "" }])

      assert_redirected_to eurostaff_page_path
      @championship.reload
      assert_equal ["2027/28", "Roma", "IT", Date.new(2028, 6, 3)],
                   [@championship.season, @championship.city, @championship.country, @championship.starts_on]
      assert_equal [{ "day" => "2028-06-03", "title" => "Day 1", "lines" => ["09:00 Doors", "10:00 Round 1"] },
                    { "day" => "2028-06-04", "title" => "Day 2", "lines" => ["10:00 Top cut"] }], @championship.schedule
      audit = AuditEvent.recent.first
      assert_equal "euro_page_changed", audit.action
      assert_includes audit.data["changed"], "city"
    end

    test "with its switch off the Final TO has no editor and a site admin still saves" do
      Euro::Permissions.set!(:final_to_edits_page, false)
      euro_sign_in users(:player_one)
      get eurostaff_page_path
      assert_response :not_found
      save(city: "Roma")
      assert_response :not_found

      reset!
      euro_sign_in users(:admin_user)
      save(city: "Roma")
      assert_equal "Roma", @championship.reload.city
    end

    test "the seats are the site admin's unless the Final TO's switch is on" do
      euro_sign_in users(:player_one)
      get eurostaff_page_path
      assert_select "input[name='championship[seats]']", count: 0
      save(seats: "400", city: "Roma")
      assert_equal [0, "Roma"], [@championship.reload.seats, @championship.city]

      Euro::Permissions.set!(:final_to_changes_seats, true)
      get eurostaff_page_path
      assert_select "input[name='championship[seats]']"
      save(seats: "400")
      assert_equal 400, @championship.reload.seats

      reset!
      Euro::Permissions.set!(:final_to_changes_seats, false)
      euro_sign_in users(:admin_user)
      save(seats: "420")
      assert_equal 420, @championship.reload.seats
    end

    test "a Final that ends before it starts is refused, with what was typed kept" do
      euro_sign_in users(:player_one)

      save(city: "Roma", starts_on: "2028-06-04", ends_on: "2028-06-03")

      assert_response :unprocessable_content
      assert_select "[data-page-errors]", text: /cannot be before the first day/
      assert_select "input[name='championship[city]'][value='Roma']"
      assert_nil @championship.reload.city
    end

    test "a banner over 4 MB is refused, a normal one and photos are kept, and a photo can be taken away" do
      euro_sign_in users(:player_one)

      save(banner: picture(5.megabytes))
      assert_response :unprocessable_content
      assert_select "[data-page-errors]", text: /4 MB at most/
      assert_not @championship.reload.banner.attached?

      save(banner: picture, logo: picture, photos: [picture, picture])
      assert_redirected_to eurostaff_page_path
      @championship.reload
      assert @championship.banner.attached? && @championship.logo.attached?
      assert_equal 2, @championship.photos.count

      save(photos: [picture], remove_photo_ids: [@championship.photos.first.id])
      assert_equal 2, @championship.reload.photos.count

      save(photos: Array.new(8) { picture })
      assert_response :unprocessable_content
      assert_equal 2, @championship.reload.photos.count
    end
  end
end
