# frozen_string_literal: true

require "test_helper"

module Organizer
  class ApiKeysControllerTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
    include FeedTournament

    setup do
      @organizer = event_organizers(:standard_organizer)
      @organizer.user.update!(handle: "coimbra-cup")
      sign_in(@organizer.user)
    end

    test "the box needs no key: the next events by the organizer's id, the page's language with it" do
      get organizer_api_path

      assert_response :success
      assert_select "[data-api-code]", /#{Regexp.escape(%(src="http://www.example.com/embed/o/#{@organizer.id}"))}/
      get organizer_api_path(locale: "pt")

      assert_select "a[data-api-see][href=?]", "/embed/o/#{@organizer.id}?lang=pt"
      assert_select "[data-sidebar-line=api][aria-current=page]", 1
    end

    test "it can show the standings of what has them, never another's" do
      build_feed_tournament
      other = TournamentBuilder.build(players: 4, organizer: EventOrganizer.create!(user: users(:player_one)))
      other.rounds.create!(type: SwissRound, number: 1)
      get organizer_api_path(box: "e-#{@t.id}")

      assert_select "[data-api-code]", %r{/embed/t/#{@t.slug}"}
      get organizer_api_path(box: "e-#{other.id}")

      assert_select "[data-api-code]", %r{/embed/o/}
      assert_select "option[value='e-#{other.id}']", 0
    end

    test "by e-mail while the admins do not let them ask; a request sent anyway goes nowhere" do
      get organizer_api_path

      assert_select "[data-api-key-state=mail] a[href^='mailto:contact@grindinstation.gg']", 1
      ask

      assert_nil @organizer.reload.api_asked_at
    end

    test "asking: told to the admins once, then waiting" do
      open_asking
      ask
      ask
      follow_redirect!

      assert_select "[data-api-key-state=waiting]", 1
      assert_equal 1, Notification.where(user: users(:admin_user), kind: "api_asked").count
      assert_equal "https://shop.example", @organizer.reload.api_ask_site
    end

    test "a request without a real site or a text comes back with what was typed" do
      open_asking
      ask site: "my shop", text: "x" * 501

      assert_response :unprocessable_content
      assert_select "[role=alert]", /full web address.*500 characters/m
      assert_select "textarea[name=text]", /x{501}/
      assert_nil @organizer.reload.api_asked_at
    end

    test "with access the key is made here and seen once; a second press on an old page makes no other" do
      ApiKey.give!(@organizer, by: users(:admin_user))
      get organizer_api_path

      assert_select "[data-api-key-state=given]", 1
      post organizer_api_path, as: :turbo_stream
      token = shown_token

      assert ApiKey.for(token)
      assert_equal "no-store", response.headers["Cache-Control"]
      post organizer_api_path, as: :turbo_stream

      assert_redirected_to organizer_api_path
      assert ApiKey.for(token)
      get organizer_api_path

      assert_not_includes response.body, token
      assert_select "[data-api-key-state=key]", /ends in #{token.last(4)}/
    end

    test "changing it ends the earlier one; taken away meanwhile nothing is made" do
      key = ApiKey.give!(@organizer, by: users(:admin_user))
      old = key.make!
      patch organizer_api_path, as: :turbo_stream

      assert_nil ApiKey.for(old)
      assert ApiKey.for(shown_token)
      key.reload.take!
      patch organizer_api_path, as: :turbo_stream

      assert_redirected_to organizer_api_path
      follow_redirect!

      assert_select "[data-api-key-state=mail] [data-api-key-gone]", /taken away/
    end

    test "one that ended by its date says so" do
      key = ApiKey.give!(@organizer, by: users(:admin_user), ends_on: Time.zone.today)
      key.make!
      travel 2.days do
        sign_in(@organizer.user)
        get organizer_api_path

        assert_select "[data-api-key-gone]", /ended on/
      end
    end

    test "after a no the day to ask again shows" do
      open_asking
      ask
      ApiKeys::Request.new(@organizer.reload).decline!
      get organizer_api_path

      assert_select "[data-api-key-state=declined]", /#{30.days.from_now.strftime('%b %Y')}/
    end

    test "a removed account leaves no key nor request" do
      open_asking
      ask
      token = ApiKeys::Request.new(@organizer.reload).give!(by: users(:admin_user)).make!
      Accounts::Anonymize.call(user: @organizer.user)

      assert_nil ApiKey.for(token)
      assert_equal 0, ApiKey.count
    end

    test "a long league stays in the list beside many newer tournaments" do
      organizer = event_organizers(:standard_organizer)
      league = League.create!(name: "Long league", event_organizer: organizer, start_time: 60.days.ago,
                              end_time: 10.days.from_now, state: "play", maximum_participants: 16)
      league.rounds.create!(number: 1)
      13.times do |i|
        Tournament.create!(name: "Small #{i}", event_organizer: organizer, start_time: (i + 1).days.ago,
                           end_time: i.days.ago, address: "Rua 1, Porto", maximum_participants: 16)
          .tap { |event| event.update_columns(state: Tournament.states["finished"]) } # rubocop:disable Rails/SkipsModelValidations
          .rounds.create!(number: 1)
      end
      choices = ApiKeys::Box.new(organizer, nil, locale: :en).grouped

      assert_includes choices[:leagues].map(&:name), "Long league"
      assert_equal ApiKeys::Box::RECENT, choices[:tournaments].size
    end

    private

    def sign_in(user)
      user.update!(password: "password123")
      post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
    end

    def open_asking = SiteSetting.set(ApiKeys::Request::SWITCH, true)

    def ask(site: "shop.example", text: "Our tournaments")
      post ask_organizer_api_path, params: { site: site, text: text }
    end

    def shown_token = response.body[/gs_[A-Za-z0-9]{32}/]
  end
end
