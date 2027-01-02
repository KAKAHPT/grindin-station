# frozen_string_literal: true

require "application_system_test_case"

# A game loss shows by itself on every open page, and it never takes away what someone else is doing there (many people
# work at once; nobody loses a pop-up, a text or anything else). Several browsers at once: a
# judge with a note half written and minutes typed, a player half way through contesting a result, an organizer who
# picked a winner, a visitor searching the pairings. Another judge gives the game loss.
class PenaltyBarLiveTest < ApplicationSystemTestCase
  include ActiveJob::TestHelper

  setup do
    @tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
    @tournament.update!(result_confirmation: "none", self_report_enabled: true)
    @round = @tournament.rounds.create!(type: SwissRound, number: 1)
    @round.update!(published: true, started_at: Time.current)
    @pod = @round.pods.find_by!(number: 1)
    @seats = @pod.seatings.order(:order).map(&:event_participant)
    clear_enqueued_jobs
  end

  test "a judge keeps the note being written and the minutes typed, and sees the red row" do
    Capybara.using_session(:judge) do
      sign_in_as(users(:organizer_user))
      visit organizer_tournament_judge_calls_path(@tournament)
      assert_streams_connected
      table = find("[data-judge-table='#{@pod.number}']")
      table.find("[data-time-menu] summary").click
      table.find("[data-custom-time] input[name=custom]").fill_in(with: "7")
      table.first("[data-seat-menu] summary").click
      within(table) { click_link "Write a note" }
      find("turbo-frame#modal [data-judge-note-form] textarea").fill_in(with: "Shuffles too little")
      mark_page
    end

    give_game_loss(@seats.last)

    Capybara.using_session(:judge) do
      assert_selector "[data-judge-table='#{@pod.number}'] li[data-penalty=game_loss]"
      assert_page_kept
      assert_equal "Shuffles too little", find("turbo-frame#modal [data-judge-note-form] textarea").value
      minutes = find("[data-judge-table='#{@pod.number}'] [data-custom-time] input[name=custom]", visible: :all)
      assert_equal "7", minutes.value
    end
  end

  test "a player half way through contesting keeps the box open and the reason typed, and sees the red row" do
    Results::Report.call(pod: @pod, participant: @seats.first, type: "Win", winner: @seats.first)
    perform_enqueued_jobs

    contester = @seats.second
    Capybara.using_session(:player) do
      contester.player.user.update!(password: "password123")
      use_phone_viewport
      sign_in_as(contester.player.user)
      visit play_me_path(@tournament.slug)
      assert_streams_connected
      find("details[data-contest] summary").click
      find("details[data-contest] input[name=reason]").fill_in(with: "I won that game")
      mark_page
    end

    give_game_loss(@seats.last)

    Capybara.using_session(:player) do
      assert_selector "#my_table li[data-penalty=game_loss]"
      assert_page_kept
      assert page.evaluate_script("document.querySelector('details[data-contest]').open"), "the contest box closed"
      assert_equal "I won that game", find("details[data-contest] input[name=reason]").value
    end
  end

  test "the organizer's picked winner and a visitor's search stay, and both see the red row" do # rubocop:disable Metrics/BlockLength
    penalised = @seats.last
    Capybara.using_session(:organizer) do
      sign_in_as(users(:organizer_user))
      visit organizer_tournament_round_path(@tournament, @round)
      assert_streams_connected
      within("#pod_#{@pod.id}") { find("li[role=button][data-name='#{@seats.first.name}']").click }
      assert_selector "#pod_#{@pod.id} li[data-selected=true]"
      mark_page
    end
    Capybara.using_session(:visitor) do
      visit play_pairings_path(@tournament.slug)
      assert_streams_connected
      find("[data-pairings-search]").fill_in(with: penalised.name)
      mark_page
    end

    give_game_loss(penalised)

    Capybara.using_session(:organizer) do
      assert_selector "#pod_#{@pod.id} li[data-penalty=game_loss]"
      assert_page_kept
      assert_selector "#pod_#{@pod.id} li[data-selected=true][data-name='#{@seats.first.name}']"
    end
    Capybara.using_session(:visitor) do
      assert_selector "[data-pairing-table] li[data-penalty=game_loss]"
      assert_page_kept
      assert_equal penalised.name, find("[data-pairings-search]").value
    end
  end

  private

  # Another judge, elsewhere: the infraction and the jobs it starts (the pod's broadcast, then the debounced refreshes).
  def give_game_loss(participant)
    Infraction.create!(player_id: participant.player_id, event: @tournament, pod: @pod, kind: "game_play_errors",
                       category: "game_rule_violation", penalty: "game_loss", description: "Drew extra cards")
    3.times { enqueued_jobs.empty? ? break : perform_enqueued_jobs }
  end

  def assert_streams_connected
    assert_selector "turbo-cable-stream-source[connected]", visible: :all
    assert_no_selector "turbo-cable-stream-source:not([connected])", visible: :all
  end

  # A full reload would drop this marker; a Turbo Stream replace or a morph refresh keeps it.
  def mark_page
    page.execute_script("window.liveMarker = true")
  end

  def assert_page_kept
    assert page.evaluate_script("window.liveMarker === true"), "the page was reloaded"
  end
end
