# frozen_string_literal: true

require "test_helper"

module Play
  class EventsControllerTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
    setup do
      @tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                            state: :registration_open)
      @tournament.update!(waitlist_enabled: true, maximum_participants: 4, description: "**Bring sleeves**",
                          prizes: "1st: Mana Crypt", address: "Rua do Grind 1, Lisboa", price: 10, currency: :euro)
      @enrolled = @tournament.event_participants.order(:created_at).to_a
      @enrolled.first.update_columns(decklist: "Kinnan, Bonder Prodigy") # rubocop:disable Rails/SkipsModelValidations
      @waiting = Array.new(2) { |i| waitlist!(i + 1) }
    end

    # Owner, 2026-12-24: the registration first (the organizer was, since 2026-12-13); the circuit's line only when
    # there is one.
    test "the registration sits above the organizer card, which names the circuit when there is one" do
      get play_event_path(@tournament.slug)

      assert_select "[data-event-organizer-card] [data-event-organizer-name]", text: @tournament.event_organizer.name
      assert_select "[data-event-circuit]", count: 0
      assert_select "[data-registration] ~ [data-event-organizer-card]"
      assert_select "[data-event-organizer-card] ~ [data-registration]", count: 0

      circuit = Circuit.create!(name: "National", event_organizer: @tournament.event_organizer)
      @tournament.update!(circuit: circuit)
      get play_event_path(@tournament.slug)

      assert_select "[data-event-circuit] a[href=?]", circuit_path(circuit), text: "National"
      assert_select "[data-event-circuit] [data-ticket-tier][data-tone=bronze]", text: "Bronze"
    end

    test "a visitor sees the event header, the About card and the counts, but no player names" do
      get play_event_path(@tournament.slug)

      assert_response :success
      assert_select ".evhead", count: 1
      assert_select "[data-event-header] h1", text: @tournament.name
      assert_select ".evhead-eyebrow", text: "Sold out · Commander / cEDH"
      assert_select ".evhead-line", text: /Lisboa · 4 players/
      assert_select "nav[data-play-tab-row] a.on[aria-current=page]", text: "Event"
      assert_select "nav[data-play-tab-row] a", count: 3
      assert_select "[data-event-header] nav.seg", count: 0
      assert_select "[data-about] .markdown strong", text: "Bring sleeves"
      assert_select "[data-about] h3", text: "Prizes"
      assert_select "[data-about] .markdown", text: /1st: Mana Crypt/
      assert_includes response.body, "Rua do Grind 1, Lisboa"
      assert_select "a[href^='https://www.google.com/maps']"
      assert_select "[data-registration] [data-counters]", text: "4/4 registered · 2 on the waiting list · 10,00 €"
      assert_select "[data-event-price]", count: 0
      assert_select "[data-enrolled], [data-waitlist]", count: 0
      (@enrolled + @waiting).each { |participant| assert_not_includes response.body, participant.name }
      assert_select "[data-you]", count: 0
    end

    test "an event paid at the venue says Payment on site, not an amount nor Free entry" do
      @tournament.update!(price: 0)
      get play_event_path(@tournament.slug)

      assert_select "[data-registration] [data-counters]", text: /· Free entry\z/

      @tournament.update!(payment_on_site: true, price: 10)
      get play_event_path(@tournament.slug)

      assert_select "[data-registration] [data-counters]", text: /· Payment on site\z/
      assert_not_predicate @tournament, :free?
    end

    # Owner, 2026-12-24: the price sits by the button; who has no button to press (registered, or registration closed)
    # reads it in About.
    test "About says the price only when the registration line does not" do
      @tournament.update!(state: :registration_closed)
      get play_event_path(@tournament.slug)

      assert_select "[data-registration] [data-counters]", text: "4/4 registered · 2 on the waiting list"
      assert_select "[data-about] [data-event-price]", text: "10,00 €", count: 1

      @tournament.update_column(:state, :registration_open) # rubocop:disable Rails/SkipsModelValidations
      sign_in_user(@enrolled.first.player.user)
      get play_event_path(@tournament.slug)

      assert_select "[data-about] [data-event-price]", text: "10,00 €", count: 1
    end

    test "a date to be announced hides the date on the event page, the lists and check-in" do
      @tournament.update!(date_tba: true, self_check_in_enabled: true, start_time: 1.hour.from_now)
      day = I18n.l(@tournament.start_time, format: "%-d %b %Y")

      get play_event_path(@tournament.slug)

      assert_select "[data-about] [data-date-tba]", text: "Date to be announced"
      assert_select "[data-about] time", count: 0
      assert_select ".evhead-line", text: /Date to be announced · Lisboa/
      assert_not_includes response.body, day
      assert_nil @tournament.check_in_opens_at
      assert_not @tournament.check_in_open?

      get events_path

      assert_select "[data-upcoming-event='#{@tournament.slug}'] [data-ticket-date]", text: "Date to be announced"
    end

    test "the About card names the pairing mode for multiplayer, and none for 1v1" do
      @tournament.update!(pairing_mode: "power")
      get play_event_path(@tournament.slug)
      assert_select "[data-event-format]", text: /Swiss rounds · Power pods · /

      duel = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                     state: :registration_open, format: "one_v_one")
      get play_event_path(duel.slug)
      assert_select "[data-event-format]", text: /Swiss pods/, count: 0
    end

    test "the About card names the uneven field only when it is byes" do
      get play_event_path(@tournament.slug)
      assert_select "[data-event-format]", text: /Pods of 3/, count: 0

      @tournament.update!(uneven_field: "byes")
      get play_event_path(@tournament.slug)
      assert_select "[data-event-format]", text: /Swiss pods · Byes · /

      duel = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                     state: :registration_open, format: "one_v_one")
      get play_event_path(duel.slug)
      assert_select "[data-event-format]", text: /Byes|Pods of 3/, count: 0
    end

    test "never shows anyone's decklist or commander, even with commanders on" do
      @tournament.update!(show_commanders_in_standings: true)

      get play_event_path(@tournament.slug)

      assert_not_includes response.body, "Kinnan, Bonder Prodigy"
    end

    test "a decklist that is a web address never shows, even with commanders on" do
      @tournament.update!(show_commanders_in_standings: true)
      @enrolled.first.update!(decklist: "https://moxfield.com/decks/secret")

      get play_event_path(@tournament.slug)

      assert_response :success
      assert_not_includes response.body, "moxfield.com"
    end

    test "a visitor is asked to sign in to enrol and gets no player items" do
      get play_event_path(@tournament.slug)

      sign_in = new_session_path(return_to: play_event_path(@tournament.slug))
      assert_select "[data-registration] a[href=?]", sign_in, text: "Sign in to register"
      assert_select "nav[data-play-nav] a", text: "My table", count: 0
      assert_select "nav[data-play-nav] a", text: "Event"
      assert_select "nav[data-play-nav] a", text: "Standings"
      assert_select "[data-play-player]", count: 0
    end

    test "a signed-in player not enrolled can enrol" do
      @tournament.update!(rules: "Be kind.")
      outsider = User.create!(name: "Outsider", email_address: "out-#{SecureRandom.hex(3)}@example.com",
                              password: "password123")
      sign_in_user(outsider)

      get play_event_path(@tournament.slug)

      assert_select "form[action=?][method=post]", tournament_event_participants_path(@tournament) do
        assert_select "input[type=checkbox][name='event_participant[accepted_terms]'][required]"
        assert_select "button", text: "Join waiting list"
      end
      assert_select "button", text: "Drop", count: 0

      post tournament_event_participants_path(@tournament), params: { event_participant: { accepted_terms: "1" } }
      follow_redirect!
      assert_redirected_to play_event_path(@tournament.slug)
      follow_redirect!
      assert_select "[data-flash]", count: 0 # the waiting list is announced in the notifications
      assert_equal ["waitlisted"], outsider.notifications.map(&:kind)
      assert_select "[data-you] [data-you-state]", text: "Waiting list #3"
    end

    test "a waiting player accepts the organizer's invite and takes the place" do
      me = @waiting.second
      sign_in_user(me.player.user)
      patch accept_invite_tournament_event_participants_path(@tournament)
      assert me.reload.waitlisted?, "no invite, no place"

      me.offer_place!
      get play_event_path(@tournament.slug)
      assert_select "[data-you] [data-place-offered] [data-accept-place]"
      assert_select "[data-you] [data-place-offered] [data-decline-place]"

      patch accept_invite_tournament_event_participants_path(@tournament)
      assert_not me.reload.waitlisted?
      assert_nil me.waitlist_invite
      assert_equal ["waitlist_promoted"], me.player.user.notifications.map(&:kind)
      assert_equal 1, @waiting.first.reload.waitlist_position
    end

    test "a waiting player declines the invite and keeps the spot" do
      me = @waiting.first
      me.offer_place!
      sign_in_user(me.player.user)

      patch decline_invite_tournament_event_participants_path(@tournament)

      assert me.reload.waitlisted?
      assert_equal "declined", me.waitlist_invite
      assert_empty me.player.user.notifications
      get play_event_path(@tournament.slug)
      assert_select "[data-place-offered]", 0
    end

    test "an enrolled player sees the You card: chips, own decklist form, cancel and My table" do
      me = @enrolled.first
      me.update!(checked_in: true)
      sign_in_user(me.player.user)

      get play_event_path(@tournament.slug)

      assert_select "[data-registration]", count: 0
      assert_select "[data-you]" do
        assert_select "[data-you-state]", text: "You are registered"
        assert_select "[data-checked-in]", text: "Checked in"
        assert_select "form[data-decklist-form][action=?]", tournament_event_participant_path(@tournament, me) do
          assert_select "input[name=_method][value=patch]"
          assert_select "input[name='event_participant[decklist]'][value=?]", "Kinnan, Bonder Prodigy"
          assert_select "button", text: "Save"
        end
        assert_select "form[action=?]", tournament_event_participant_path(@tournament, me) do
          assert_select "input[name=_method][value=delete]"
          assert_select "button[data-drop-confirm]", text: "Drop"
        end
      end
      (@enrolled - [me]).each { |participant| assert_not_includes response.body, participant.name }
      assert_select "button", text: "Register", count: 0
      assert_select "nav[data-play-nav] a[href=?]", play_me_path(@tournament.slug), text: "My table"
      assert_select "[data-play-header-nav] a[href=?]", play_me_path(@tournament.slug), text: "My table"
    end

    test "the player saves their decklist from the You card until round 1 is published, then it is read-only" do
      me = @enrolled.first
      sign_in_user(me.player.user)

      patch tournament_event_participant_path(@tournament, me),
            params: { event_participant: { decklist: "https://moxfield.com/decks/mine" } }
      assert_equal "https://moxfield.com/decks/mine", me.reload.decklist

      @tournament.update_column(:state, :swiss) # rubocop:disable Rails/SkipsModelValidations
      @tournament.rounds.create!(type: SwissRound, number: 1).update!(published: true)
      get play_event_path(@tournament.slug)

      assert_select "[data-you]" do
        assert_select "form[data-decklist-form]", count: 0
        assert_select "input[data-decklist-locked][readonly][value=?]", "https://moxfield.com/decks/mine"
        assert_select "p", text: /locked/
      end

      patch tournament_event_participant_path(@tournament, me), params: { event_participant: { decklist: "x" } }
      assert_equal "https://moxfield.com/decks/mine", me.reload.decklist
    end

    test "a waitlisted player can cancel but has no table" do
      sign_in_user(@waiting.first.player.user)

      get play_event_path(@tournament.slug)

      assert_select "[data-you] [data-you-state]", text: "Waiting list #1"
      assert_select "button", text: "Drop"
      assert_select "nav[data-play-nav] a", text: "My table", count: 0
      assert_select "[data-play-header-nav] a", text: "My table", count: 0
    end

    test "the organizer gets a Manage link" do
      sign_in_user(users(:organizer_user))

      get play_event_path(@tournament.slug)

      assert_select "a[href=?]", organizer_tournament_path(@tournament), text: "Manage"
      assert_select "[data-registration] [data-counters]", text: %r{\A4/4 registered}
      assert_select "[data-enrolled], [data-waitlist]", count: 0
    end

    test "a sold-out event says so and offers the waiting list; with a free place it is Registration open" do
      sign_in_user(User.create!(name: "Late", email_address: "late-#{SecureRandom.hex(3)}@example.com",
                                password: "password123"))

      get play_event_path(@tournament.slug)
      assert_select ".evhead-eyebrow", text: "Sold out · Commander / cEDH"
      assert_select "[data-registration] .text-warn", text: "The event is full."
      assert_select "[data-registration] button", text: "Join waiting list"

      get play_event_path(@tournament.slug, locale: "pt")
      assert_select ".evhead-eyebrow", text: /\AEsgotado · /
      assert_select "[data-registration] button", text: "Entrar na lista de espera"

      @tournament.update!(maximum_participants: 8)
      get play_event_path(@tournament.slug, locale: "en")
      assert_select ".evhead-eyebrow", text: "Registration open · Commander / cEDH"
      assert_select "[data-registration] button", text: "Register"
    end

    test "a sold-out event without a waiting list shows Registration is full and no enrol form" do
      @waiting.each(&:destroy!)
      @tournament.update!(waitlist_enabled: false)
      sign_in_user(User.create!(name: "Shut Out", email_address: "shut-#{SecureRandom.hex(3)}@example.com",
                                password: "password123"))

      get play_event_path(@tournament.slug)

      assert_select ".evhead-eyebrow", text: "Sold out · Commander / cEDH"
      assert_select "[data-registration] [data-full]", text: "Registration is full."
      assert_select "[data-registration] [data-counters]", text: "4/4 registered"
      assert_select "[data-registration] form", count: 0
      assert_select "[data-registration] button", count: 0
    end

    test "the state chip follows the event" do
      @tournament.update_column(:state, :swiss) # rubocop:disable Rails/SkipsModelValidations
      round = @tournament.rounds.create!(type: SwissRound, number: 1)
      round.update!(published: true)
      get play_event_path(@tournament.slug)
      assert_select ".evhead-eyebrow", text: "Swiss round 1 · Commander / cEDH"

      round.update!(started_at: Time.current)
      get play_event_path(@tournament.slug)
      assert_select ".evhead-eyebrow", text: "Swiss round 1 · Commander / cEDH · live"

      @tournament.update_columns(state: :single_elimination, top_cut_size: 16) # rubocop:disable Rails/SkipsModelValidations
      get play_event_path(@tournament.slug)
      assert_select ".evhead-eyebrow", text: /\ATop 16 · /

      @tournament.update_column(:state, :finished) # rubocop:disable Rails/SkipsModelValidations
      get play_event_path(@tournament.slug, locale: "pt")
      assert_select ".evhead-eyebrow", text: %r{\ATerminado · Commander / cEDH}
    end

    test "the old event address redirects to the public page" do
      get tournament_path(@tournament)

      assert_redirected_to play_event_path(@tournament.slug)
    end

    test "an unknown slug is not found" do
      get play_event_path("no-such-event")

      assert_response :not_found
    end

    # One attachment query for the cover, two for the organizer card (its logo, else the person's photo), each once.
    test "the event header shows the cover, loaded with the event (one blob query, attachments looked up once)" do
      @tournament.cover.attach(io: Rails.root.join("test/fixtures/files/cover1.jpg").open, filename: "cover1.jpg",
                               content_type: "image/jpeg")
      queries = []
      count = ->(*, payload) { queries << payload[:sql] if payload[:sql].include?("active_storage") }
      ActiveSupport::Notifications.subscribed(count, "sql.active_record") { get play_event_path(@tournament.slug) }

      assert_response :success
      assert_select "[data-event-header] .evhead-ban[style*='cover1.jpg']"
      assert_equal 3, queries.count { |sql|
        sql.start_with?(%(SELECT "active_storage_attachments"))
      }, queries.join("\n")
      assert_equal 1, queries.count { |sql| sql.start_with?(%(SELECT "active_storage_blobs")) }, queries.join("\n")
    end

    private

    def waitlist!(position)
      user = User.create!(name: "Waiting #{position}", password: "password123",
                          email_address: "wait-#{position}-#{SecureRandom.hex(3)}@example.com")
      @tournament.event_participants.create!(player: user.player, accepted_terms: true, waitlisted: true,
                                             waitlist_position: position)
    end

    def sign_in_user(user)
      user.update!(password: "password123")
      post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
    end
  end
end
