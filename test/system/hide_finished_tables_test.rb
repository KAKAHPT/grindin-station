# frozen_string_literal: true

require "application_system_test_case"

# Hide finished over the tables of a round: they leave as their results come in, a search still finds them, and the
# TV screen follows.
class HideFinishedTablesTest < ApplicationSystemTestCase
  include ActiveJob::TestHelper

  setup do
    @tournament = TournamentBuilder.build(players: 12, organizer: event_organizers(:standard_organizer))
    @round = @tournament.rounds.create!(type: SwissRound, number: 1)
    @round.update!(published: true, started_at: 5.minutes.ago)
    @first, @second, @third = @round.pods.order(:number).to_a
    report(@first)
    clear_enqueued_jobs
    sign_in_as(users(:organizer_user))
  end

  test "the finished tables leave, one that finishes leaves by itself, and off brings them all back" do
    visit organizer_tournament_round_path(@tournament, @round)
    assert_connected
    assert_tables @first, @second, @third
    switch.click
    assert_tables @second, @third
    assert_selector "[data-hide-finished] [aria-checked=true]"

    report(@second)
    assert_tables @third
    assert_no_text "All tables have finished."
    report(@third)
    assert_tables
    assert_text "All tables have finished."

    switch.click
    assert_tables @first, @second, @third
    assert_no_text "All tables have finished."
  end

  test "a search looks through the finished tables too" do
    @tournament.update!(hide_finished_tables: true)
    visit organizer_tournament_round_path(@tournament, @round)
    assert_tables @second, @third
    # The longest name: "Jogador 1" is found in "Jogador 12" too.
    fill_in "table-search", with: @first.event_participants.map(&:name).max_by { |name| name[/\d+/].to_i }
    assert_tables @first
    fill_in "table-search", with: ""
    assert_tables @second, @third
  end

  test "a table whose Add time menu is open waits for it, and the phone's page scrolls again" do
    use_phone_viewport
    @tournament.update!(hide_finished_tables: true)
    visit organizer_tournament_round_path(@tournament, @round)
    assert_connected
    find("#pod_#{@second.id} [data-time-menu] summary").click
    report(@second)
    assert_selector "#pod_#{@second.id} [data-time-menu][open] .seat-menu-panel"
    find("body").send_keys(:escape)
    assert_tables @third
    assert_no_selector "html.seat-menu-open"
  end

  test "the TV screen follows the switch and each result" do
    visit play_screen_path(@tournament.slug)
    assert_connected
    assert_selector "[data-screen] article", count: 3
    perform_enqueued_jobs do
      @tournament.update!(hide_finished_tables: true)
      LiveBroadcasts.refresh_pairings(@tournament.id)
    end
    assert_selector "[data-screen] article", count: 2
    assert_selector "[data-screen-latest]", text: /Table #{@first.number}/i
  end

  test "the switch is in the title's line, inside the page, on every phone and in every language" do
    [[390, "en"], [360, "pt"], [360, "es"], [320, "es"]].each do |width, locale|
      use_phone_viewport(width: width, height: 844)
      visit organizer_tournament_round_path(@tournament, @round, locale: locale)
      title = box("[data-tables-title]")
      row = box("[data-hide-finished]")
      button = box("[data-hide-finished] [role=switch]")
      assert_operator title["right"], :<=, row["left"], "#{width} #{locale}"
      assert_operator button["right"], :<=, width - 15, "#{width} #{locale}"
      assert_operator row["height"], :<=, 56, "#{width} #{locale}"
    end
  end

  private

  def switch = find("[data-hide-finished] [role=switch]")
  def assert_connected = assert_selector("turbo-cable-stream-source[connected]", visible: :all)
  def box(part) = find(part).evaluate_script("this.getBoundingClientRect().toJSON()")

  def assert_tables(*pods)
    assert_selector "[data-round-tables] > [id^='pod_']", count: pods.size
    pods.each { |pod| assert_selector "#pod_#{pod.id}" }
  end

  def report(pod)
    perform_enqueued_jobs { Results::Apply.call(pod: pod, type: "Win", winner: pod.event_participants.first) }
  end
end
