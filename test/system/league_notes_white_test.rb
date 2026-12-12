# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-06: on a computer the league's short notes were grey and hard to read; they are white now: Tables
# ("Tables cannot be opened right now"), My round ("You are not at a table right now"), Games and Feed ("No game has
# finished yet"), and the viewer's W-L-D and win rate under their name and place.
class LeagueNotesWhiteTest < ApplicationSystemTestCase
  WHITE = 650

  setup do
    @league = LeagueBuilder.build(players: 4, organizer: users(:organizer_user).event_organizer)
    participant = @league.event_participants.order(:created_at).first
    @user = User.create!(name: participant.name, email_address: "liga-white-#{SecureRandom.hex(4)}@example.com",
                         password: "password123", confirmed_at: Time.current)
    participant.update!(player: @user.player)
    sign_in_as(@user)
  end

  test "the notes of My round, Games and Feed and the viewer's record are white" do
    visit league_path(@league, tab: "mine")
    assert_white "[data-no-table] p"
    assert_white "[data-league-record]"
    assert_white "[data-league-win-label]"

    visit league_path(@league, tab: "played")
    assert_white "[data-none-played]"

    visit league_path(@league, tab: "feed")
    assert_white "[data-none-played]"
  end

  test "the Tables note says white when tables cannot be opened" do
    @league.update_column(:state, League.states.fetch("registration_closed")) # rubocop:disable Rails/SkipsModelValidations
    visit league_path(@league, tab: "tables")
    assert_white "[data-tables-closed]"
  end

  # Owner on a phone, 2026-12-12: My round's Tables button white with black letters (a visitor and a player alike).
  test "My round's Tables button is white with black letters" do
    use_phone_viewport
    visit league_path(@league, tab: "mine")
    button = "[data-no-table] a"
    assert_selector button, text: I18n.t("leagues.tabs.tables")
    assert_operator page.evaluate_script("getComputedStyle(document.querySelector('#{button}')).color")
      .scan(/\d+/).first(3).sum(&:to_i), :<=, 150, "black letters"
    assert_operator page.evaluate_script(<<~JS).scan(/\d+/).first(3).sum(&:to_i), :>=, 700, "white button"
      (() => { const s = getComputedStyle(document.querySelector("#{button}"));
               return s.backgroundImage.match(/rgba?([^)]*)/)?.[0] || s.backgroundColor; })()
    JS
  end

  # Owner on staging, 2026-12-11 (phone): "No table is waiting for players" and the visitor's "Register to open or
  # join tables" were grey on grey; every note of the Tables tab is white, on phones as on computers.
  test "the Tables tab's notes are white for a visitor and an enrolled player" do
    use_phone_viewport
    visit league_path(@league, tab: "tables")
    assert_white "[data-none-waiting]"
    assert_white "[data-open-table] p"

    Capybara.reset_sessions!
    use_phone_viewport
    visitor = User.create!(name: "Visitante", email_address: "liga-visit-#{SecureRandom.hex(4)}@example.com",
                           password: "password123", confirmed_at: Time.current)
    sign_in_as(visitor)
    visit league_path(@league, tab: "tables")
    assert_white "[data-tables-visitor] [data-registration-lead]"
  end

  # Owner, 2026-12-07: on a computer the one-line notes with their button float on the background, without a box.
  test "on a computer My round's and Tables' notes have no box" do
    visit league_path(@league, tab: "mine")
    assert_equal "rgba(0, 0, 0, 0)", background_of("[data-no-table]")

    visit league_path(@league, tab: "tables")
    assert_equal "rgba(0, 0, 0, 0)", background_of("[data-open-table]")
  end

  # Owner, 2026-12-09: the Feed's "No game has finished yet" centred, with no box behind it.
  test "on a computer the Feed's note is centred, without a box" do
    visit league_path(@league, tab: "feed")
    assert_selector "[data-league-feed] [data-none-played]"
    assert_equal "rgba(0, 0, 0, 0)", background_of("[data-league-feed] [data-none-played]")
    assert_equal "none", page.evaluate_script(
      "getComputedStyle(document.querySelector('[data-league-feed] [data-none-played]')).boxShadow"
    )
    assert_equal "center", page.evaluate_script(
      "getComputedStyle(document.querySelector('[data-league-feed] [data-none-played]')).textAlign"
    )
  end

  private

  def assert_white(selector)
    assert_selector selector
    ink = page.evaluate_script("getComputedStyle(document.querySelector(#{selector.to_json})).color.match(/\\d+/g)" \
                               ".slice(0, 3).map(Number).reduce((a, b) => a + b)")
    assert_operator ink, :>=, WHITE, "#{selector} is white"
  end

  def background_of(css)
    page.evaluate_script("getComputedStyle(document.querySelector(#{css.to_json})).backgroundColor")
  end
end
