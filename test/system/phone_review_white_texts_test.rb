# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-07 (second phone review): no grey letters on grey boxes. Form labels and help lines, the Judge
# Center, the featured boxes and filter bars on Events, the event's You box and a player's path are white; dates sit
# in the middle of their field; on a phone a field's text is 16 px (the iPhone's zoom is stopped by its viewport, see
# test/integration/iphone_no_zoom_test.rb).
class PhoneReviewWhiteTextsTest < ApplicationSystemTestCase
  WHITE = "rgb(255, 255, 255)"
  FIELD_SIZE = "getComputedStyle(document.querySelector('form[data-filter-bar] input')).fontSize"

  setup do
    @organizer = users(:organizer_user)
    use_phone_viewport(width: 390, height: 844)
  end

  test "event settings: labels, help lines and section titles are white; dates are centred in their field" do
    league = LeagueBuilder.build(players: 4, organizer: @organizer.event_organizer)
    sign_in_as(@organizer)
    visit organizer_league_path(league, tab: "edit")

    [".field > label", ".form-help", ".form-section"].each { |css| assert_equal WHITE, colour_of(css) }
    date = "input[type=datetime-local].field-input"
    assert_equal %w[none flex center], page.evaluate_script(<<~JS)
      (() => { const s = getComputedStyle(document.querySelector("#{date}")); return [s.appearance, s.display, s.alignItems] })()
    JS
  end

  test "the Judge Center's grey texts are white" do
    tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
    sign_in_as(@organizer)
    visit organizer_tournament_judge_calls_path(tournament)

    assert_equal WHITE, colour_of("[data-judge-waiting] h2")
    assert_equal "700",
                 page.evaluate_script("getComputedStyle(document.querySelector('[data-judge-waiting] h2')).fontWeight")
  end

  test "events: the featured box's date and the filter bar's texts are white, and a field's text is 16 px" do
    event = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                    state: :registration_open)
    event.update_columns(featured: true) # rubocop:disable Rails/SkipsModelValidations
    visit events_path

    assert_equal WHITE, colour_of(".evb .evb-lead")
    assert_equal WHITE, colour_of(".evb .evb-seg a:not(.seg-on)")
    assert_equal WHITE, colour_of("[data-featured-strip] .lp-feat-mini .text-muted")
    assert_equal WHITE, colour_of("form[data-filter-fold] .filter-fold-btn")
    assert_equal WHITE, colour_of("[data-view-switch].seg a:not(.seg-on)")
    assert_equal "16px",
                 page.evaluate_script(FIELD_SIZE)
  end

  test "an event banner's date and players line is white" do
    event = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                    state: :registration_open)
    visit play_event_path(event.slug)

    assert_equal WHITE, colour_of(".evhead-line")
  end

  test "the You box's titles and help line are white" do
    event = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                    state: :registration_open)
    me = event.event_participants.order(:created_at).first
    me.player.user.update!(password: "password123")
    sign_in_as(me.player.user)
    visit play_event_path(event.slug)

    assert_equal WHITE, colour_of("[data-you] label.text-muted")
    # Drop is bordeaux, not the hard red.
    assert_equal "rgb(110, 26, 38)",
                 page.evaluate_script("getComputedStyle(document.querySelector('.you-drop')).backgroundColor")
  end

  test "a player's path: table, seat and With: are white" do
    tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
    tournament.update_columns(swiss_rounds_count: 1, top_cut_size: 0) # rubocop:disable Rails/SkipsModelValidations
    round = tournament.rounds.create!(type: SwissRound, number: 1)
    round.update!(published: true, started_at: 1.hour.ago)
    TournamentBuilder.play_round!(tournament, winners: { 1 => 0, 2 => :draw })
    winner = round.pods.find_by!(number: 1).seatings.order(:order).first.event_participant
    tournament.update!(state: :finished)
    visit play_standings_path(tournament.slug)
    click_link winner.name

    within("dialog[data-player-path-dialog][open]") { assert_selector ".path-step" }
    assert_equal WHITE, colour_of(".path-step .text-muted")
    # The labels under the four numbers: a much lighter grey, not white.
    assert_equal "rgb(213, 218, 224)", colour_of("[data-player-path] .path-stats dt")
    assert_equal "rgb(227, 230, 234)", colour_of("[data-path-profile]")
  end

  test "on a computer the decklist and commander fields' hint and text are almost white" do
    event = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                    state: :registration_open)
    me = event.event_participants.order(:created_at).first
    me.player.user.update!(password: "password123")
    page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
    sign_in_as(me.player.user)
    visit play_event_path(event.slug)

    assert_equal ["rgb(227, 230, 234)", "1"], page.evaluate_script(<<~JS)
      (() => { const s = getComputedStyle(document.querySelector("[data-you] input.field-input"), "::placeholder"); return [s.color, s.opacity] })()
    JS
  end

  test "my events: Starts and the decklist title on a ticket are white" do
    event = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                    state: :registration_open)
    me = event.event_participants.order(:created_at).first
    me.player.user.update!(password: "password123")
    sign_in_as(me.player.user)
    visit my_events_path

    assert_equal WHITE, colour_of("[data-my-starts]")
    assert_equal WHITE, colour_of("[data-my-decklist]")
  end

  private

  def colour_of(css)
    assert_selector css, visible: :all
    page.evaluate_script("getComputedStyle(document.querySelector(#{css.to_json})).color")
  end
end
