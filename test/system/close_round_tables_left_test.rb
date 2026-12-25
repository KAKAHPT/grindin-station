# frozen_string_literal: true

require "application_system_test_case"

# Beside Close round, how many tables are missing and which (owner, 2026-12-24): the line and the button's look follow
# the tables while the organizer watches; on a phone the line stands over the button.
class CloseRoundTablesLeftTest < ApplicationSystemTestCase
  include ActiveJob::TestHelper

  setup do
    @tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
    @round = @tournament.rounds.create!(type: SwissRound, number: 1)
    @round.update!(published: true, started_at: Time.current)
    @first, @last = @round.pods.order(:number).to_a
    clear_enqueued_jobs
    sign_in_as(users(:organizer_user))
  end

  test "the line and the button follow the tables live, and the button closes the round" do
    page.driver.browser.manage.window.resize_to(1440, 900)
    visit organizer_tournament_round_path(@tournament, @round)
    assert_selector "turbo-cable-stream-source[connected]", visible: :all
    assert_selector "[data-tables-left]", text: "2 tables still to finish: #{@first.number}, #{@last.number}"
    line, button = boxes
    assert_operator line["right"], :<, button["left"]
    assert_in_delta middle(line), middle(button), 1

    result(@first)
    assert_selector "[data-tables-left]", text: "1 table still to finish: #{@last.number}"
    assert_selector "[data-round-close] .btn-secondary"
    result(@last)
    assert_no_selector "[data-tables-left]"

    find("[data-round-close] .btn-primary").click
    assert_text I18n.t("rounds.next_round_created")
    assert_predicate @round.reload, :past?
  end

  test "on a phone the line stands over the button, which stays as wide as the bar" do
    use_phone_viewport(width: 390, height: 844)
    visit organizer_tournament_round_path(@tournament, @round)
    line, button = boxes
    assert_operator line["bottom"], :<=, button["top"]
    bar = find("[data-organizer-round-bar]").evaluate_script("this.getBoundingClientRect().width")
    assert_in_delta bar, button["width"], 1
    assert_equal 390, page.evaluate_script("document.documentElement.scrollWidth")
  end

  private

  def result(pod)
    perform_enqueued_jobs { Results::Apply.call(pod: pod, type: "Win", winner: pod.event_participants.first) }
  end

  def boxes
    ["[data-tables-left]", "[data-round-close] button"].map do |part|
      find(part).evaluate_script("this.getBoundingClientRect().toJSON()")
    end
  end

  def middle(box) = box["top"] + (box["height"] / 2)
end
