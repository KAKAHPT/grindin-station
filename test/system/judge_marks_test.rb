# frozen_string_literal: true

require "application_system_test_case"

# "Watch this table" in a browser: a tap in the menu, the time counting in both places, and a menu open while another
# judge moves.
class JudgeMarksSystemTest < ApplicationSystemTestCase
  include ActiveJob::TestHelper

  # The browser is the next test's too: it goes back to its own size.
  teardown { page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride") }

  setup do
    @event = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
    round = @event.rounds.create!(type: SwissRound, number: 1)
    round.update!(published: true, started_at: Time.current)
    @pod, @other = round.pods.order(:number).to_a
    @judge = User.create!(name: "Teresa Gil", email_address: "teresa@example.com", password: "password123")
    EventStaff.create!(event: @event, user: @judge, role: "judge")
    clear_enqueued_jobs
    sign_in_as(users(:organizer_user))
  end

  test "on a phone: the reasons in a sheet, one tap, the time counts, and Leave" do
    use_phone_viewport
    visit organizer_tournament_judge_calls_path(@event)
    menu(@pod).find("summary").click
    assert_equal "fixed", page.evaluate_script(
      "getComputedStyle(document.querySelector('[data-judge-watch-menu][open] .seat-menu-panel')).position"
    )
    click_button "Slow play"

    within("[data-judge-table='1']") do
      assert_selector "[data-judge-watching]", text: /Slow play · 0:0[1-9]/, wait: 5
      assert_no_selector "[data-judge-watch-menu]"
      click_button "Leave table"
      assert_no_selector "[data-judge-watching]"
      assert_selector "[data-judge-watch-menu]"
    end
  end

  test "another judge's watch comes in by itself and leaves an open menu open" do
    visit organizer_tournament_judge_calls_path(@event)
    assert_no_selector "turbo-cable-stream-source:not([connected])", visible: :all
    menu(@other).find("summary").click
    JudgeMarks::Watch.call(event: @event, pod: @pod, judge: @judge, reason: "problem")
    perform_enqueued_jobs

    assert_selector "[data-judge-table='1'] [data-judge-watching]", text: "Teresa Gil is watching this table", wait: 8
    assert_selector "[data-judge=watching]", text: /Watching table 1 · 0:0[1-9]/
    assert_selector "[data-judge-watch-menu][open]", count: 1
    click_button "Just watching"
    assert_selector "[data-judge-table='2'] [data-judge-watching]", text: "is watching this table"
  end

  test "a long name stays inside the judges' list and the table's card" do
    @judge.update!(name: "Maria Fernanda de Albuquerque e Vasconcelos Monteiro")
    @pod.update!(extra_time: 13)
    JudgeMarks::Watch.call(event: @event, pod: @pod, judge: @judge, reason: "last_tables")

    [[1440, false], [360, true]].each do |width, mobile|
      page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: width, height: 900,
                                                                            deviceScaleFactor: 1, mobile: mobile)
      visit organizer_tournament_judge_calls_path(@event, locale: "es")
      assert_selector "[data-judge-watching]", text: "Últimas mesas de la ronda"
      assert_equal 0, page.evaluate_script(<<~JS), "past the edge at #{width} px"
        [...document.querySelectorAll("[data-judges], [data-judges] *, [data-judge-table], [data-judge-table] *")]
          .filter((el) => el.checkVisibility() && !el.closest("details:not([open]) > :not(summary)") &&
            el.getBoundingClientRect().right > document.documentElement.clientWidth).length
      JS
    end
  end

  private

  def menu(pod) = find("[data-judge-table='#{pod.number}'] [data-judge-watch-menu]")
end
