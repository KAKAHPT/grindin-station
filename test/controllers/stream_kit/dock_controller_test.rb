# frozen_string_literal: true

require "test_helper"

module StreamKit
  class DockControllerTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
    include StreamKitTestHelper

    setup do
      @owner = users(:organizer_user).tap { |user| user.update!(password: "password123") }
      @tournament = streamed_tournament
      @kit = stream_kit
    end

    def person(name)
      User.create!(name: name, email_address: "#{name.parameterize}@example.com", password: "password123")
    end

    def staff(name, role) = person(name).tap { |user| EventStaff.create!(event: @tournament, user: user, role: role) }

    test "sign in, open the event, put a table on stream, and the page in OBS has it" do
      dock_sign_in(@owner)
      assert_equal ["events", true, @tournament.id], [json["phase"], json["first"], json["events"].first["id"]]

      dock_send("event", id: @tournament.id)
      assert_equal ["event", true, true], json.values_at("phase", "can_brand", "mine")
      dock_act("take", number: 1)
      assert_response :success

      get stream_live_state_path, headers: { "Authorization" => "Bearer #{@kit.overlay_token}" }
      assert_equal ["table", 4], [json["screen"], json.dig("table", "seats").size]
    end

    test "the cookie opens the dock and nothing else of the site" do
      dock_sign_in(@owner)
      cookie = response.headers["Set-Cookie"].to_s

      assert_match(%r{gs_dock=.*path=/stream/dock}i, cookie)
      assert_match(/httponly/i, cookie)
      get organizer_root_path
      assert_redirected_to new_session_path
    end

    test "a wrong password, a blocked and an unconfirmed account stay out" do
      dock_sign_in(@owner, password: "nope")
      assert_equal "wrong", json["error"]

      blocked = person("Blocked One").tap { |user| user.update!(blocked_at: Time.current) }
      dock_sign_in(blocked)
      assert_equal "blocked", json["error"]

      person("New One").tap { |user| user.update_columns(confirmed_at: nil); dock_sign_in(user) } # rubocop:disable Rails/SkipsModelValidations, Style/Semicolon
      assert_equal "unconfirmed", json["error"]
    end

    test "another site's page cannot send anything" do
      dock_sign_in(@owner)
      post stream_dock_event_path, params: { id: @tournament.id }, as: :json
      assert_response :not_found

      post stream_dock_event_path, params: { id: @tournament.id }, as: :json, headers: HEADERS.merge("Origin" => "https://evil.test")
      assert_response :not_found
      assert_nil @kit.reload.event_id
    end

    test "judges, scorekeepers, players and strangers have no event to open" do
      people = [staff("Judge One", "judge"), staff("Score One", "scorekeeper"), person("Nobody One"),
                @tournament.event_participants.first.player.user.tap { |user| user.update!(password: "password123") }]
      people.each do |user|
        dock_sign_in(user)
        assert_equal [[], true, false], json.values_at("events", "none", "own"), user.name
        dock_send("event", id: @tournament.id)
        assert_response :forbidden
        dock_send("event", id: "practice")
        assert_response :forbidden
      end
    end

    test "the dock is in English until another language is picked in it, whatever the site's" do
      cookies[:locale] = "pt"
      get stream_dock_path
      assert_select "html[lang=en]"
      get stream_dock_path(language: "es")
      assert_select "html[lang=es]"
      get stream_dock_path(locale: "pt") # an address saved in OBS before
      assert_select "html[lang=es]"
      assert_equal "pt", cookies[:locale]
      dock_send("session", email: @owner.email_address, password: "password123")
      dock_send("event", id: @tournament.id)
      dock_send("brand", for: "event", colour: "azul")
      assert_match(/\AColor /, json["say"])
    end

    test "the language on stream is saved with the brand" do
      dock_sign_in(@owner)
      dock_send("event", id: @tournament.id)
      assert_equal "en", json.dig("live", "lang")
      dock_send("brand", for: "all", language: "es")
      assert_equal "es", json.dig("live", "lang")
    end

    test "saving for all my events reaches the one being looked at; a colour needs no #" do
      dock_sign_in(@owner)
      dock_send("event", id: @tournament.id)
      dock_send("brand", for: "event", link: "only.here", colour: "#ff0000")
      dock_send("brand", for: "all", link: "every.where", colour: "7FA8FF")
      assert_response :success

      brand = json.dig("live", "brand")
      assert_equal ["every.where", "#7fa8ff"], brand.values_at("link", "colour")
      dock_send("brand", for: "event", colour: "blue")
      assert_match(/\AColour /, json["say"])
      post "/stream/dock/brand?language=pt", params: { for: "event", colour: "azul" }, headers: HEADERS, as: :json
      assert_match(/\ACor /, json["say"])
    end

    test "a Caster of another event cannot take the one on stream off the air" do
      other = streamed_tournament
      caster = person("Other Caster").tap { |user| EventStaff.create!(event: other, user: user, role: "caster") }
      @kit.update!(event: @tournament)
      command(@kit, "take", number: 1)
      @kit.update!(obs_seen_at: Time.current)
      dock_sign_in(caster)

      dock_send("event", id: other.id)
      assert_equal [409, "busy"], [response.status, json["error"]]
      assert_equal [@tournament.id, "table"], [@kit.reload.event_id, Stage.of(@kit)["screen"]]

      @kit.update!(obs_seen_at: 5.minutes.ago)
      dock_send("event", id: other.id)
      assert_response :success
      assert_equal other.id, @kit.reload.event_id
    end

    test "nor in the hours after it finishes, with the champion on stream" do
      other = streamed_tournament
      caster = person("Late Caster").tap { |user| EventStaff.create!(event: other, user: user, role: "caster") }
      @kit.update!(event: @tournament, obs_seen_at: Time.current)
      @tournament.rounds.last.update_columns(finished_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
      @tournament.update_columns(state: Tournament.states[:finished]) # rubocop:disable Rails/SkipsModelValidations
      dock_sign_in(caster)

      dock_send("event", id: other.id)
      assert_equal [409, "busy"], [response.status, json["error"]]
    end

    test "the brand edited from the list of events is the general one; the last event keeps its own look" do
      dock_sign_in(@owner)
      dock_send("event", id: @tournament.id)
      dock_send("brand", for: "event", name: "Special Final", colour: "#ff0000")
      dock_sign_in(@owner)
      assert_equal "events", json["phase"]
      assert_not_equal "Special Final", json.dig("brand", "name")

      dock_send("brand", for: "all", name: "Everyday")
      assert_response :success
      assert_equal "Everyday", json.dig("brand", "name")
      assert_equal "Special Final", @kit.brands.find_by(event: @tournament).name
    end

    test "with the open event canceled the kit's own person still edits the brand" do
      dock_sign_in(@owner)
      dock_send("event", id: @tournament.id)
      @tournament.update_columns(state: Tournament.states[:canceled]) # rubocop:disable Rails/SkipsModelValidations
      dock_send("brand", for: "all", name: "After it")
      assert_response :success
      assert_equal "After it", @kit.main_brand.reload.name
    end

    test "a refused picture is answered in words, in the three languages" do
      dock_sign_in(@owner)
      dock_send("event", id: @tournament.id)
      said = { en: "must be a JPEG", pt: "tem de ser uma imagem", es: "debe ser una imagen" }
      said.keys.product(%w[brand sponsors]).each do |locale, path|
        gif = Rack::Test::UploadedFile.new(StringIO.new("GIF89a#{"\0" * 40}"), "image/png",
                                           original_filename: "logo.png")
        post "/stream/dock/#{path}?language=#{locale}", params: { name: "Shop", logo: gif }, headers: HEADERS
        assert_response :unprocessable_content
        assert_includes json["say"], said[locale], "#{locale} #{path}"
      end
    end

    test "the number of the news never goes back, whatever was read before" do
      old = Kit.find(@kit.id)
      3.times { Kit.find(@kit.id).changed! }
      SaveBrand.call(kit: old, attributes: { name: "Late" })
      assert_equal @kit.version + 4, @kit.reload.version
    end

    test "a new password ends the docks, and a phone's yes not collected yet" do
      dock_sign_in(@owner)
      row, _, secret = Pairing.start!
      row.answer!(@owner)
      @owner.sign_out_everywhere!

      dock_send("event", id: @tournament.id)
      assert_response :unauthorized
      dock_send("pairing/collect", secret: secret)
      assert_response :gone
    end

    test "a suspended organizer's stream and a canceled event stop at once, for the Staff too" do
      dock_sign_in(staff("Caster Two", "caster"))
      dock_send("event", id: @tournament.id)
      overlay = { headers: { "Authorization" => "Bearer #{@kit.overlay_token}" } }
      stops =
        lambda do
          dock_act("take", number: 1)
          assert_response :forbidden
          get stream_live_state_path, **overlay
          assert_response :gone
        end

      @kit.event_organizer.update!(suspended_at: Time.current)
      stops.call
      @kit.event_organizer.update!(suspended_at: nil)
      get stream_live_state_path, **overlay
      assert_response :success
      @tournament.update_columns(state: Tournament.states[:canceled]) # rubocop:disable Rails/SkipsModelValidations
      stops.call
    end

    test "signing in again on the same browser leaves one dock" do
      3.times { dock_sign_in(@owner) }
      assert_equal 1, Dock.where(user: @owner).count
    end

    test "a deleted account takes its kit with it" do
      Accounts::Anonymize.call(user: @owner)
      assert_not Kit.exists?(@kit.id)
    end

    test "a caster's link from home is good for one event" do
      link = -> { CasterLink.new(@kit.reload, 1).send_url }
      @kit.update!(event: @tournament)
      first = link.call
      assert_equal first, link.call
      @kit.update!(event: streamed_tournament)
      assert_not_equal first, link.call
    end

    test "a Caster runs the stream but does not change the brand" do
      dock_sign_in(staff("Caster One", "caster"))
      dock_send("event", id: @tournament.id)
      dock_act("take", number: 1)
      assert_response :success
      assert_not json["can_brand"]

      dock_send("brand", name: "Mine")
      assert_response :forbidden
      dock_send("sponsors", name: "Mine")
      assert_response :forbidden
    end

    test "an Organizer of the Staff changes the look of that event only, never the kit's own nor its sponsors" do
      dock_sign_in(staff("Helper One", "organizer"))
      dock_send("event", id: @tournament.id)
      dock_send("brand", for: "all", name: "Another name")

      assert_response :success
      assert_equal "Another name", @kit.brand_for(@tournament).name
      assert_not_equal "Another name", @kit.brand_for(nil).name
      dock_send("sponsors", name: "Mine")
      assert_response :forbidden
    end

    test "taken off the Staff, or the kit taken away: the next press is refused" do
      helper = staff("Caster Two", "caster")
      dock_sign_in(helper)
      dock_send("event", id: @tournament.id)
      EventStaff.where(user: helper).delete_all
      dock_send("act", do: "show", rev: 0, screen: "end")
      assert_response :forbidden

      dock_sign_in(@owner)
      dock_send("event", id: @tournament.id)
      @kit.update!(revoked_at: Time.current)
      dock_send("act", do: "show", rev: 0, screen: "end")
      assert_response :forbidden
      get stream_dock_state_path
      assert_equal ["events", true], json.values_at("phase", "none")
    end

    test "a new password, a blocked account and signing out end the dock" do
      dock_sign_in(@owner)
      @owner.sign_out_everywhere!
      get stream_dock_state_path
      assert_equal "signed_out", json["phase"]

      dock_sign_in(@owner)
      @owner.update!(blocked_at: Time.current)
      dock_send("event", id: @tournament.id)
      assert_response :unauthorized
    end

    test "the phone's yes signs the dock in once; its no does not" do
      dock_send("pairing")
      code, secret = json.values_at("code", "secret")
      dock_send("pairing/collect", secret: secret)
      assert json["waiting"]

      Pairing.waiting_for(code).answer!(@owner)
      dock_send("pairing/collect", secret: secret)
      assert_equal "events", json["phase"]
      dock_send("pairing/collect", secret: secret)
      assert_response :gone

      dock_send("pairing")
      Pairing.waiting_for(json["code"].downcase).answer!(nil)
      dock_send("pairing/collect", secret: json["secret"])
      assert_response :gone
    end

    test "a report reaches the admins with what was on stream, and no player's name" do
      admin = person("Admin One").tap { |user| user.update_columns(admin: true) } # rubocop:disable Rails/SkipsModelValidations
      dock_sign_in(@owner)
      dock_send("event", id: @tournament.id)
      dock_act("take", number: 1)
      dock_send("report", kind: "graphics", body: "<script>x</script>", errors: ["12:00 /act: 500", "x" * 900])

      report = Report.sole
      assert_equal [@tournament.id, 1, "table"], [report.event_id, *report.context.values_at("table", "screen")]
      assert_equal 200, report.context["errors"].last.size
      assert_not_includes report.context.to_json, @tournament.event_participants.first.name
      assert_equal ["stream_kit_report"], Notification.where(user: admin).pluck(:kind)
      dock_send("report", kind: "nonsense")
      assert_response :unprocessable_content
    end

    test "with the module off nothing answers" do
      Features.settings = Features.launch
      [stream_dock_path, stream_live_path, stream_connect_path].each do |path|
        get path
        assert_response :not_found, path
      end
    ensure
      Features.settings = nil
    end
  end
end
