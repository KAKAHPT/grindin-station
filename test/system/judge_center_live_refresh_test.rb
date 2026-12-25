# frozen_string_literal: true

require "application_system_test_case"

# A judge call that comes in while the page is still being refreshed for the one before it, or while a message is sent,
# shows by itself (2026-12-25): Turbo drops a refresh asked for during another, and a form sent stops the one on its
# way, so on a slow network the call stayed off the judge's open page until something else changed.
class JudgeCenterLiveRefreshTest < ApplicationSystemTestCase
  include ActiveJob::TestHelper

  # Every page the browser asks for again takes one second and a half more to arrive.
  SLOW = <<~JS
    const real = window.fetch;
    window.fetch = async (url, options) => {
      const answer = await real(url, options);
      if ((options?.method || "GET").toUpperCase() !== "GET" || String(url).endsWith("/up")) return answer;
      await new Promise((done, cut) => {
        setTimeout(done, 1500);
        options?.signal?.addEventListener("abort", () => cut(new DOMException("cut", "AbortError")));
      });
      return answer;
    };
    window.asked = 0;
    document.addEventListener("turbo:visit", () => { window.asked += 1; });
  JS

  setup do
    @tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
    @tournament.rounds.create!(type: SwissRound, number: 1).update!(published: true, started_at: Time.current)
    @pods = @tournament.rounds.sole.pods.order(:number).to_a
    clear_enqueued_jobs
    sign_in_as(users(:organizer_user))
    visit organizer_tournament_judge_calls_path(@tournament)
    assert_no_selector "turbo-cable-stream-source:not([connected])", visible: :all
    page.execute_script(SLOW)
  end

  test "a second call during the refresh for the first one shows, and the page then stays quiet" do
    call_from(@pods.first)
    assert_equal 1, asked(1)
    call_from(@pods.last)

    assert_selector "[data-judge-call-clock]", count: 2, wait: 8
    sleep 2
    assert_equal 2, page.evaluate_script("window.asked"), "refreshed once more, not for ever"
  end

  test "a call whose refresh was stopped by a message sent shows after it" do
    find("[data-message-open=players]").click
    find("dialog[data-message-dialog=players] textarea").fill_in(with: "Round 2 starts at three")
    call_from(@pods.first)
    asked(1)
    find("dialog[data-message-dialog=players] [data-message-send]").click

    assert_selector "[data-judge-call-clock]", count: 1, wait: 10
  end

  private

  def call_from(pod)
    JudgeCall.create!(event: @tournament, pod: pod, participant: pod.event_participants.first, reason: "Rules question")
    sleep 0.6 # calls close together are told once
    perform_enqueued_jobs
  end

  # The refresh is on its way.
  def asked(times)
    40.times { page.evaluate_script("window.asked") >= times ? break : sleep(0.05) }
    page.evaluate_script("window.asked")
  end
end
