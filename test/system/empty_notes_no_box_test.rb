# frozen_string_literal: true

require "application_system_test_case"

# A sentence saying there is nothing here ("No upcoming events", "No table is waiting for
# players", "Tables show here once the league starts", the Judge Center's notes…) never sits inside a box, on phones
# as on computers. Every such note carries data-empty-note and floats on the page's background.
class EmptyNotesNoBoxTest < ApplicationSystemTestCase # rubocop:disable Metrics/ClassLength
  LOOK = <<~JS
    (() => [...document.querySelectorAll("[data-empty-note]")].map((el) => {
      const s = getComputedStyle(el);
      return { what: el.outerHTML.slice(0, 90), background: s.backgroundColor, image: s.backgroundImage,
               shadow: s.boxShadow, border: [s.borderTopWidth, s.borderRightWidth, s.borderBottomWidth, s.borderLeftWidth],
               blur: s.backdropFilter };
    }))()
  JS

  setup do
    @organizer = users(:organizer_user)
    @league = LeagueBuilder.build(players: 4, organizer: @organizer.event_organizer)
    participant = @league.event_participants.order(:created_at).first
    @player = User.create!(name: participant.name, email_address: "vazio-#{SecureRandom.hex(4)}@example.com",
                           password: "password123", confirmed_at: Time.current)
    participant.update!(player: @player.player)
  end

  test "phone: the player's nothing-here notes have no box" do
    use_phone_viewport
    sign_in_as(@player)
    { "mine" => "[data-no-table]", "played" => "[data-none-played]", "feed" => "[data-none-played]",
      "tables" => "[data-none-waiting]" }.each do |tab, note|
      visit league_path(@league, tab: tab)
      assert_selector "#{note}[data-empty-note]"
      assert_no_box
    end

    visit my_events_path(show: "saved")
    assert_selector "[data-my-none][data-empty-note]"
    assert_no_box
  end

  test "phone: the organizer's nothing-here notes have no box" do
    league = LeagueBuilder.build(players: 4, organizer: @organizer.event_organizer, state: :registration_open)
    use_phone_viewport
    sign_in_as(@organizer)

    visit organizer_league_path(league, tab: "tables")
    assert_selector "[data-no-tables][data-empty-note]"
    assert_no_box

    visit organizer_league_path(league, tab: "judge")
    assert_selector "[data-judge-empty=waiting][data-empty-note]"
    assert_selector "[data-judge-latest-none][data-empty-note]"
    assert_no_box
  end

  test "computer: the same notes have no box either" do
    sign_in_as(@player)
    visit league_path(@league, tab: "tables")
    assert_selector "[data-none-waiting][data-empty-note]"
    assert_no_box

    visit my_events_path(show: "past")
    assert_selector "[data-empty-note]"
    assert_no_box
  end

  private

  # Same rule on a profile whose results are private (2026-12-21).
  test "phone: a private profile's note has no box" do
    User.create!(name: "Rita Privada", handle: "rita-privada", password: "password123", show_results: false,
                 email_address: "privada-#{SecureRandom.hex(3)}@example.com")
    use_phone_viewport
    visit profile_path("rita-privada")
    assert_selector "[data-profile-results-hidden][data-empty-note]"
    assert_no_box
  end

  # A league's "No standings yet." still sat in a box.
  test "phone and computer: No standings yet has no box" do
    empty = LeagueBuilder.build(players: 0, organizer: @organizer.event_organizer)
    [[390, 844], [1280, 900]].each do |width, height|
      page.driver.browser.manage.window.resize_to(width, height)
      visit league_path(empty, tab: "standings")
      assert_selector "[data-league-standings][data-empty-note]"
      assert_no_box
      assert_equal words_look(play_pairings_path(alone.slug), "[data-waiting-pairings] p"),
                   words_look(league_path(empty, tab: "standings"), "[data-standings-empty] p"), "#{width} px"
    end
  end

  test "a tournament's empty or unpublished standings look like Waiting for pairings" do
    [[390, 844], [1280, 900]].each do |width, height|
      page.driver.browser.manage.window.resize_to(width, height)
      waiting = words_look(play_pairings_path(alone.slug), "[data-waiting-pairings] p")
      alone.update!(hide_standings_until_finished: false)
      assert_equal waiting, words_look(play_standings_path(alone.slug), "[data-standings-empty] p"), "#{width} px"
      assert_no_box
      alone.update!(hide_standings_until_finished: true)
      assert_equal waiting, words_look(play_standings_path(alone.slug), "[data-standings-hidden] p"), "#{width} px"
      assert_no_box
    end
  end

  # "Tables cannot be opened right now" still sat in a box.
  test "phone and computer: Tables cannot be opened has no box" do
    @league.update_column(:state, League.states.fetch("registration_closed")) # rubocop:disable Rails/SkipsModelValidations
    [[390, 844], [1280, 900]].each_with_index do |(width, height), index|
      page.driver.browser.manage.window.resize_to(width, height)
      sign_in_as(@player) if index.zero?
      visit league_path(@league, tab: "tables")
      assert_selector "[data-tables-closed][data-empty-note]"
      assert_no_box
    end
  end

  # A tournament nobody is in yet.
  def alone
    @alone ||= TournamentBuilder.build(players: 0, organizer: @organizer.event_organizer, state: :registration_open)
  end

  def words_look(path, selector)
    visit path
    assert_selector selector
    page.evaluate_script(<<~JS, selector)
      (() => {
        const s = getComputedStyle(document.querySelector(arguments[0]));
        return [s.fontFamily, s.fontSize, s.fontWeight, s.color, s.textAlign];
      })()
    JS
  end

  def assert_no_box
    notes = page.evaluate_script(LOOK)
    assert_predicate notes, :any?
    notes.each { |note| assert_plain(note) }
  end

  def assert_plain(note)
    assert_includes ["rgba(0, 0, 0, 0)", "transparent"], note["background"], note["what"]
    assert_equal %w[none none], note.values_at("image", "shadow"), note["what"]
    assert_equal %w[0px 0px 0px 0px], note["border"], note["what"]
    assert_includes ["none", nil, ""], note["blur"], note["what"]
  end
end
