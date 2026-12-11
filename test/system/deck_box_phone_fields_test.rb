# frozen_string_literal: true

require "application_system_test_case"

# Owner on staging, 2026-12-11: on a phone the deck box's two fields (the My decks list and the pasted link) wrote
# their text at the 16 px of every phone field, far larger than the rest of the box, and cut the commanders' names.
class DeckBoxPhoneFieldsTest < ApplicationSystemTestCase
  setup do
    @previous_agent = ENV.fetch("MOXFIELD_USER_AGENT", nil)
    ENV["MOXFIELD_USER_AGENT"] = "MoxKey; test"
    @event = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                     state: :registration_open)
    @user = User.create!(name: "Deck Player", email_address: "deck-#{SecureRandom.hex(4)}@example.com",
                         password: "password123", confirmed_at: Time.current)
    deck = @user.decks.create!(moxfield_id: "jrEYWVwmNkmcu1ykoAIHBg", name: "4CP", state: "ready",
                               data: decks(:four_c_p).data, imported_at: 1.hour.ago)
    Registrations::Enroll.call(event: @event, player: @user.player)
    @event.event_participants.find_by!(player: @user.player).freeze_deck(deck)
    use_phone_viewport
    sign_in_as @user
  end

  teardown { ENV["MOXFIELD_USER_AGENT"] = @previous_agent }

  def size_of(selector)
    page.evaluate_script("getComputedStyle(document.querySelector(#{selector.to_json})).fontSize")
  end

  test "the deck box's fields are small on a phone, other fields keep their 16 px" do
    visit play_event_path(@event.slug)

    assert_selector ".deck-box select", visible: :all
    assert_equal "13px", size_of(".deck-box select")
    assert_equal "13px", size_of(".deck-box .deck-paste input")
    assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth")

    # The same box on a /my-events ticket (owner's second photo, 2026-12-11).
    visit my_events_path(view: "grid")
    assert_selector ".deck-box select", visible: :all
    assert_equal "13px", size_of(".deck-box select")
    assert_equal "13px", size_of(".deck-box .deck-paste input")

    visit account_path
    assert_equal "16px", size_of("input[name='user[name]']")
  end
end

# Owner on staging, 2026-12-11: the league page's About, wager and registration texts were grey on grey boxes.
class LeagueAboutWhiteTest < ApplicationSystemTestCase
  WHITE = "rgb(255, 255, 255)"
  ABOUT_TITLES = %w[dt h3].freeze

  def colour_of(selector)
    page.evaluate_script("getComputedStyle(document.querySelector(#{selector.to_json})).color")
  end

  test "the league's About, wager and registration texts are white on phones and computers" do
    league = LeagueBuilder.build(players: 2, organizer: users(:organizer_user).event_organizer)
    league.update!(description: "A league for everyone.", wager_percentage: 5)
    user = User.create!(name: "League Player", email_address: "league-#{SecureRandom.hex(4)}@example.com",
                        password: "password123", confirmed_at: Time.current)
    Registrations::Enroll.call(event: league, player: user.player)
    sign_in_as user

    [false, true].each do |phone|
      use_phone_viewport if phone
      visit league_path(league, tab: "about")
      assert_equal WHITE, colour_of("[data-about] dt")
      assert_equal WHITE, colour_of("[data-about] dd")
      assert_equal WHITE, colour_of("[data-about] h3")
      assert_equal WHITE, colour_of("[data-about] .markdown")
      assert_equal WHITE, colour_of("[data-league-wager] p.text-muted")
      assert_equal WHITE, colour_of("[data-league-deck] > p")
    end
  end

  # Owner on a phone, 2026-12-11: the labels (When, Where, Price, Players) and the section titles (More information,
  # Prizes, Rules…) white and bold, on the league's About and the tournament's About alike.
  test "the About labels and section titles are white and bold, league and tournament" do
    league = LeagueBuilder.build(players: 2, organizer: users(:organizer_user).event_organizer)
    league.update!(description: "A league for everyone.")
    tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
    tournament.update!(description: "A stop of the circuit.", prizes: "Store credit for the top 4.")

    [false, true].each do |phone|
      use_phone_viewport if phone
      [league_path(league, tab: "about"), play_event_path(tournament.slug)].each do |path|
        visit path
        ABOUT_TITLES.each do |tag|
          assert_selector "[data-about] #{tag}"
          assert_equal WHITE, colour_of("[data-about] #{tag}"), "#{path} #{tag}"
          assert_operator weight_of("[data-about] #{tag}"), :>=, 700, "#{path} #{tag} bold"
        end
      end
    end
  end

  def weight_of(selector)
    page.evaluate_script("Number(getComputedStyle(document.querySelector(#{selector.to_json})).fontWeight)")
  end
end
