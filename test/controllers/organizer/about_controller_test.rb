# frozen_string_literal: true

require "test_helper"

module Organizer
  # Organizer mode → About: description, location, links and banner, shown on the public organizer page.
  class AboutControllerTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
    setup do
      @user = users(:organizer_user)
      post session_path, params: { session: { email_address: @user.email_address, password: "password123" } }
    end

    test "the organizer index links to About, the form saves, and the public page shows it" do # rubocop:disable Metrics/BlockLength
      get organizer_tournaments_path
      assert_select "a[data-organizer-about][href=?]", edit_organizer_about_path, text: "About"

      get edit_organizer_about_path
      assert_response :success
      assert_select "form[action=?][enctype='multipart/form-data']", organizer_about_path

      patch organizer_about_path, params: {
        event_organizer: { description: "cEDH in Lisbon since 2022.\nMonthly leagues.", location: "Lisboa, Portugal",
                           links: { website: "https://cedhpt.com", discord: "https://discord.gg/cedhpt", x: "" },
                           banner: fixture_file_upload("cover1.jpg", "image/jpeg") }
      }
      assert_redirected_to edit_organizer_about_path
      organizer = @user.reload.event_organizer
      assert_equal "Lisboa, Portugal", organizer.location
      assert_equal({ "website" => "https://cedhpt.com", "discord" => "https://discord.gg/cedhpt" }, organizer.links)
      assert organizer.banner.attached?

      get organizer_profile_path(@user.handle)
      assert_select "[data-organizer-header][data-organizer-banner]"
      assert_select "[data-organizer-location]", text: /Lisboa, Portugal/
      assert_select "[data-organizer-description]", text: /cEDH in Lisbon since 2022/
      assert_select "[data-organizer-links] a[data-organizer-link=website][href='https://cedhpt.com'][aria-label=Website]"
      assert_select "[data-organizer-links] a[data-organizer-link=website] svg use[href$='#globe']"
      assert_select "[data-organizer-links] a[data-organizer-link=discord][title=Discord] svg use[href$='#discord']"
      assert_select "[data-organizer-links] a[data-organizer-link=x]", count: 0
      assert_select "[data-upcoming-event].lp-evr-lg", count: 0

      circuit = Circuit.create!(name: "Liga Lisboa", event_organizer: organizer)
      get organizer_profile_path(@user.handle)
      assert_select "[data-organizer-circuits] a[data-circuit='#{circuit.id}']", text: /Liga Lisboa/
    end

    test "an address without https:// is put right" do
      patch organizer_about_path, params: { event_organizer: { links: { instagram: " instagram.com/loja ",
                                                                        website: "http://loja.pt" } } }
      assert_redirected_to edit_organizer_about_path
      assert_equal({ "instagram" => "https://instagram.com/loja", "website" => "http://loja.pt" },
                   @user.reload.event_organizer.links)
    end

    test "a link that is not a full URL is refused" do
      patch organizer_about_path(section: "links"),
            params: { event_organizer: { links: { instagram: "cedh.portugal" } } }
      assert_response :unprocessable_entity
      assert_select "[data-organizer-profile=links] [role=alert]", text: /Instagram must be a full address/
      assert_select "input[name='event_organizer[links][instagram]'][value='cedh.portugal']"
      assert_equal({}, @user.reload.event_organizer.links)
    end

    test "a player without an organizer is sent away" do
      player = users(:player_one)
      player.update!(password: "password123")
      post session_path, params: { session: { email_address: player.email_address, password: "password123" } }
      get edit_organizer_about_path
      assert_response :redirect
      assert_not_equal 200, response.status
    end

    # Listed by default; the organizer chooses to hide from the organizers list.
    test "the form has the list choice, ticked by default; unticking hides the organizer, ticking lists again" do
      visibility = edit_organizer_about_path(section: "visibility")
      get visibility
      assert_select "input[type=checkbox][name='event_organizer[listed]'][checked]"

      patch organizer_about_path(section: "visibility"), params: { event_organizer: { listed: "0" } }
      assert_redirected_to visibility
      assert_not @user.reload.event_organizer.listed?
      get visibility
      assert_select "input[type=checkbox][name='event_organizer[listed]']:not([checked])"
      assert_select "[data-organizer-unlisted]"

      patch organizer_about_path, params: { event_organizer: { listed: "1" } }
      assert_predicate @user.reload.event_organizer, :listed?
    end

    test "the profile is three pages, under its line in the menu and in the phones' button" do
      { "profile" => ["Profile", %w[logo banner name location description], "Save profile"],
        "links" => ["Links", %w[links], "Save links"],
        "visibility" => ["Visibility", %w[listed], "Save visibility"] }.each do |section, (name, fields, save)|
        get edit_organizer_about_path(section: section)

        assert_select "h1", text: "Organizer profile"
        assert_select "[data-organizer-profile=#{section}] h2", text: name
        assert_select "[data-sidebar-sections] a", 3
        assert_select "[data-sidebar-sections] a[aria-current=page]", { count: 1, text: name }
        assert_select ".tabs-drawer-links a[aria-current=page]", { count: 1, text: name }
        assert_select "form[action=?]", organizer_about_path(section: (section unless section == "profile"))
        inputs = css_select("[data-organizer-profile] form [name^='event_organizer[']")
        assert_equal fields, inputs.map { |input| input["name"][/\[(\w+)\]/, 1] }.uniq
        assert_select "[data-organizer-profile] form button[type=submit]", { count: 1, text: save }
      end
    end

    test "only the profile's own pages show its three lines in the menu, and an unknown page is the first" do
      get organizer_settings_path
      assert_select "[data-sidebar-sections]", 0

      get edit_organizer_about_path(section: "zz")
      assert_response :success
      assert_select "[data-organizer-profile=profile]"
    end

    test "each page saves only its own fields" do
      organizer = @user.event_organizer
      organizer.update!(name: "Coimbra Cup", location: "Coimbra", listed: false,
                        links: { "website" => "https://loja.pt" })

      patch organizer_about_path, params: { event_organizer: { name: "Porto Cup", location: "Porto" } }
      assert_redirected_to edit_organizer_about_path
      patch organizer_about_path(section: "links"), params: { event_organizer: { links: { website: "https://b.pt" } } }
      assert_redirected_to edit_organizer_about_path(section: "links")

      organizer.reload
      assert_equal ["Porto Cup", "Porto", false], [organizer.name, organizer.location, organizer.listed]
      assert_equal({ "website" => "https://b.pt" }, organizer.links)
    end

    # Blank, the organizer shows the person's: the page shows it too, instead of an empty place.
    test "without a logo or a banner the pictures are the player account's" do
      @user.avatar.attach(io: File.open(file_fixture("cover1.jpg")), filename: "a.jpg", content_type: "image/jpeg")
      @user.banner.attach(io: File.open(file_fixture("cover2.jpg")), filename: "b.jpg", content_type: "image/jpeg")
      get edit_organizer_about_path

      assert_select "[data-picture-preview=logo] img:not([hidden])[src]", 1
      assert_select "[data-picture-preview=banner] img:not([hidden])[src]", 1
    end
  end
end
