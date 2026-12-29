# frozen_string_literal: true

require "application_system_test_case"

# The Judge Center's rounds and the window with what was recorded in them, on every screen.
class JudgeCenterRoundsTest < ApplicationSystemTestCase
  setup do
    @event = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer), state: :swiss)
    rounds = [1, 2].map { |number| @event.rounds.create!(type: SwissRound, number: number) }
    rounds.each { |round| round.update_columns(published: true, started_at: 3.hours.ago, finished_at: 1.hour.ago) } # rubocop:disable Rails/SkipsModelValidations
    pods = rounds.first.pods.order(:number).to_a
    12.times { |n| infraction(pods[n % 2], n) }
    @event.update_columns(state: "finished") # rubocop:disable Rails/SkipsModelValidations
    sign_in_as(users(:organizer_user))
  end

  teardown { page.driver.browser.manage.window.resize_to(1280, 960) }

  test "a round's window opens over the page, scrolls inside with the export in sight, and closes" do
    [[390, 844], [320, 640], [820, 1100], [1440, 900]].each do |width, height|
      use_phone_viewport(width: width, height: height)
      visit organizer_tournament_judge_calls_path(@event, round: 1, locale: ("es" if width == 320) || "en")
      assert_equal width, page.evaluate_script("document.documentElement.scrollWidth"), "#{width} px"
      find("[data-see-infractions]").click

      assert_selector "[data-modal-card] [data-log-row=infraction]", count: 12
      card, button, rows, body = page.evaluate_script(<<~JS)
        (() => {
          const box = (name) => document.querySelector(name).getBoundingClientRect(), of = ({ left, right, top, bottom }) => [left, right, top, bottom]
          const body = document.querySelector("[data-modal-body]")
          return [of(box("[data-modal-card]")), of(box("[data-modal-card] [data-infraction-document]")),
                  Math.max(...[...document.querySelectorAll(".jl *")].map((node) => node.getBoundingClientRect().right)),
                  [body.scrollHeight > body.clientHeight, body.scrollWidth <= body.clientWidth]]
        })()
      JS
      assert_operator card[0], :>=, 0, "#{width} px"
      assert_operator card[1], :<=, width, "#{width} px"
      assert_operator button[3], :<=, height, "the export is in sight at #{width} px"
      assert_operator [rows, button[1]].max, :<=, card[1] - 12, "#{width} px"
      assert_equal [true, true], body, "the list scrolls inside the window, only down, at #{width} px"

      find("[data-judge-tool-close]").click
      assert_no_selector "[data-modal-card]"
    end
  end

  test "Round and All rounds change the window in place, and Escape closes it" do
    visit organizer_tournament_judge_calls_path(@event)
    assert_selector "[data-judge-past-round] h2", text: "Tables of round 2"
    click_on "See infractions"
    assert_text "No infractions in this round."

    within("[data-modal-card]") { click_on "All rounds" }
    assert_selector "[data-modal-card] h4", text: "Round 1"
    assert_selector "[data-judge-past-round] h2", text: "Tables of round 2"
    find("body").send_keys(:escape)
    assert_no_selector "[data-modal-card]"
  end

  test "on a phone one button says the round and opens the others" do
    use_phone_viewport
    visit organizer_tournament_judge_calls_path(@event)
    assert_no_selector "[data-judge-rounds] > .pill-seg"
    find(".jl-menu summary", text: "Round 2").click
    within(".jl-menu") { click_on "Round 1" }

    assert_selector "[data-judge-past-round] h2", text: "Tables of round 1"
    assert_selector ".jl-menu summary", text: "Round 1"
  end

  private

  def infraction(pod, number)
    Infraction.create!(event: @event, player: pod.event_participants[number % 4].player, pod: pod,
                       kind: "tournament_errors", category: "slow_play", given_by: users(:organizer_user),
                       penalty: number.even? ? "warning" : "game_loss",
                       description: "Warned twice, then played on for another turn")
  end
end
