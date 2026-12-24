# frozen_string_literal: true

require "application_system_test_case"

# The report-only policy must stay quiet on the pages used on an event day, so it can be enforced later.
class ContentSecurityPolicyTest < ApplicationSystemTestCase
  setup do
    @tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
    @round = @tournament.rounds.create!(type: SwissRound, number: 1)
    @round.update!(published: true, started_at: Time.current)
    @player = @round.pods.order(:number).first.seatings.order(:order).first.event_participant.player.user
    @player.update!(password: "password123")
  end

  test "the landing, play pages and organizer round page log no CSP violation" do
    visit root_path
    assert_selector "body"
    assert_no_csp_violations "landing"

    sign_in_as(@player)
    { "event" => play_event_path(@tournament.slug), "me" => play_me_path(@tournament.slug),
      "pairings" => play_pairings_path(@tournament.slug), "standings" => play_standings_path(@tournament.slug),
      "timer" => play_timer_path(@tournament.slug) }.each do |name, path|
      visit path
      assert_selector "body"
      assert_no_csp_violations name
    end

    Capybara.using_session(:organizer) do
      sign_in_as(users(:organizer_user))
      visit organizer_tournament_round_path(@tournament, @round)
      assert_text "Table 1"
      assert_no_csp_violations "organizer round"
    end
  end

  # Public pages and Organizer mode start from two scripts. Going from one to the other without a reload, the second
  # one has to load too (written in the page, the first page's policy refused it), or the hints of a table's headings
  # stay dead until the page is opened again.
  test "from a public page to Organizer mode the page's own script loads and its hints work" do
    sign_in_as(users(:organizer_user))
    visit play_event_path(@tournament.slug)
    page.driver.browser.logs.get(:browser)
    page.execute_script("Turbo.visit(arguments[0])", organizer_tournament_event_participants_path(@tournament))

    assert_selector "th[data-tooltip-target=tooltip-rank]"
    assert_hint "rank"

    page.execute_script("Turbo.visit(arguments[0])", play_event_path(@tournament.slug))
    assert_current_path play_event_path(@tournament.slug)
    page.execute_script("Turbo.visit(arguments[0])", organizer_tournament_event_participants_path(@tournament))
    assert_selector "th[data-tooltip-target=tooltip-rank]"
    assert_hint "rank"
    assert_no_csp_violations "way there and back"
  end

  private

  # Off the heading first: the script may arrive after the mouse.
  def assert_hint(column)
    shown =
      (1..10).any? do
        find("th[data-tooltip-target=tooltip-wld]").hover
        find("th[data-tooltip-target=tooltip-#{column}]").hover
        page.has_css?("#tooltip-#{column}.opacity-100", wait: 0.5)
      end
    assert shown, "the hint of the #{column} heading does not open"
  end

  def assert_no_csp_violations(page_name)
    messages = page.driver.browser.logs.get(:browser).map(&:message)
    violations = messages.grep(/Content Security Policy|Content-Security-Policy/i)
    assert_empty violations, "CSP violations on the #{page_name} page"
  end
end
