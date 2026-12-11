# frozen_string_literal: true

require "test_helper"

module Euro
  class PublicCircuitTest < ActionDispatch::IntegrationTest
    include EuroCircuit

    setup do
      @spain = euro_country_to(users(:player_two), country: "ES")
      @catalunya = euro_regional_to(users(:player_three), parent: @spain)
      @portugal = euro_country_to(users(:player_four), country: "PT")
      euro_seats(100)
      euro_pool("ES", 30)
      @catalunya.update!(tickets: 10)
    end

    test "the Overview lists the accepted events still to play, soonest first, and counts them" do
      later = euro_accepted(@spain, tickets: 4)
      later.event.update_columns(start_time: 20.days.from_now) # rubocop:disable Rails/SkipsModelValidations
      sooner = euro_accepted(@catalunya, tickets: 2)
      sooner.event.update_columns(start_time: 5.days.from_now) # rubocop:disable Rails/SkipsModelValidations
      played = euro_accepted(@spain, tickets: 3, state: :finished)
      pending = Event.create!(event: euro_tournament(@spain), role: @spain, country: "ES", tickets_asked: 1, tickets: 1,
                              state: "with_final", state_since: Time.current)
      canceled = euro_accepted(@spain, tickets: 1)
      canceled.event.update_column(:state, Tournament.states[:canceled]) # rubocop:disable Rails/SkipsModelValidations

      get euro_path
      assert_select "[data-euro-next] [data-euro-event]", count: 2
      assert_select "[data-euro-next] [data-euro-event]:first-of-type", text: /#{sooner.event.name}/
      assert_select "[data-euro-next] [data-euro-event='#{later.id}']", text: /4 tickets/
      [played, pending, canceled].each { |entry| assert_select "[data-euro-event='#{entry.id}']", count: 0 }
      assert_select "[data-euro-figure='events'] b", text: /1\s*of 3/
      assert_select "[data-euro-soon]", count: 0
    end

    test "the Organizers tab lists every TO with an accepted event, and nobody else" do
      euro_accepted(@spain, tickets: 4)
      euro_accepted(@spain, tickets: 3, state: :finished)
      euro_accepted(@catalunya, tickets: 2)
      euro_accepted(@portugal, tickets: 5)

      get euro_path(tab: "organizers")
      assert_select "[data-euro-organizer]", count: 3
      assert_select "[data-euro-organizer]:first-of-type", text: /#{@spain.user.name}/
      assert_select "[data-euro-organizer='#{@spain.id}']" do
        assert_select "[data-played]", text: "1"
        assert_select "[data-to-come]", text: "1"
        assert_select "[data-tickets]", text: "7"
      end
      assert_select "[data-euro-tabs] a", text: /Organizers\s*3/
    end

    test "with no event yet the page says so in every language and shows no empty list" do
      %w[en pt es].each do |locale|
        get euro_path(locale: locale)
        assert_response :success
        assert_select "[data-euro-next]", count: 0
        get euro_path(tab: "organizers", locale: locale)
        assert_select "[data-euro-organizer]", count: 0
        assert_select "[data-euro-soon]"
      end
    end

    test "the Euro Discord shows on top once its link is set, and only a Discord invite is taken" do
      championship = Championship.current
      get euro_path
      assert_select "a[data-euro-discord]", count: 0

      championship.update!(discord_url: "https://discord.gg/cedh-euro")
      get euro_path
      assert_select "[data-euro-hero] a[data-euro-discord][href='https://discord.gg/cedh-euro'][rel~='noopener']"

      ["http://discord.gg/x", "https://evil.example/discord.gg/x", "javascript:alert(1)",
       "https://discord.gg/"].each do |link|
        assert_not championship.update(discord_url: link), link
      end
      assert championship.update(discord_url: "https://discord.com/invite/AbC-12")
    end

    test "the Final TO sets the Discord link on the public page form" do
      euro_final_to(users(:player_one))
      euro_sign_in users(:player_one)

      get eurostaff_page_path
      assert_select "input[name='championship[discord_url]']"
      patch eurostaff_page_path, params: { championship: { discord_url: " https://discord.gg/cedh-euro " } }
      assert_equal "https://discord.gg/cedh-euro", Championship.current.discord_url
      patch eurostaff_page_path, params: { championship: { discord_url: "https://example.com" } }
      assert_response :unprocessable_content
      assert_equal "https://discord.gg/cedh-euro", Championship.current.reload.discord_url
    end
  end
end
