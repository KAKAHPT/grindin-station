# frozen_string_literal: true

require "application_system_test_case"

# "Ask the head judge" in a browser: the window and what is typed in it outlive somebody else's change, the head judge
# decides, and long names and a long ruling stay on the card.
class AskHeadJudgeSystemTest < ApplicationSystemTestCase # rubocop:disable Metrics/ClassLength
  include ActiveJob::TestHelper

  # The browser is the next test's too: it goes back to its own size.
  teardown { page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride") }

  setup do
    @event = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
    round = @event.rounds.create!(type: SwissRound, number: 1)
    round.update!(published: true, started_at: Time.current)
    @pod, @other = round.pods.order(:number).to_a
    @miguel = judge("Miguel Sá")
    @teresa = judge("Teresa Gil", head_judge: true)
    @call = @event.judge_calls.create!(pod: @pod, participant: @pod.event_participants.first, reason: "Rules")
    @call.acknowledge!(by: @miguel)
    clear_enqueued_jobs
  end

  test "on a phone: another call comes in while the ruling is typed; asked, then kept by the head judge" do
    use_phone_viewport
    sign_in_as(@miguel)
    center
    click_button "Ask the head judge"
    fill_in "ruling", with: "It does not resolve"
    find(".switch-row", text: "It is a player's appeal").click
    JudgeCalls::Open.call(event: @event, pod: @other, reason: "Another question")
    perform_enqueued_jobs
    assert_selector "[data-judge-waiting-count]", text: "1", visible: :all, wait: 8

    assert_field "ruling", with: "It does not resolve"
    assert_checked_field "appeal"
    click_button "Ask", exact: true
    assert_no_selector "dialog[open]"
    assert_selector "[data-judge-ruling]", text: "Appeal\nMiguel Sá ruled: It does not resolve"
    assert_no_button "Keep ruling"

    use_another_session
    sign_in_as(@teresa)
    center
    click_button "Keep ruling"
    within("dialog[open]") { click_button "+3" }
    assert_selector "[data-judge-history] [data-judge-asked]",
                    text: "Appeal: Miguel Sá ruled “It does not resolve”. Teresa Gil kept the ruling."
    assert_equal 3, @pod.reload.extra_time
  end

  test "the window goes with Back and Escape, and without a ruling nothing is sent" do
    sign_in_as(@miguel)
    center
    click_button "Ask the head judge"
    click_button "Ask", exact: true
    assert_selector "dialog[open] textarea:invalid"
    click_button "Back"
    assert_no_selector "dialog[open]"
    click_button "Ask the head judge"
    find("dialog[open] textarea").send_keys(:escape)
    assert_no_selector "dialog[open]"
    assert_nil @call.reload.asked_at
  end

  test "the call resolved by somebody else takes the window with it and leaves a page that answers" do
    sign_in_as(@miguel)
    center
    click_button "Ask the head judge"
    @call.close!(by: @teresa)
    perform_enqueued_jobs

    assert_no_selector "dialog[open]", wait: 8
    assert_equal false, page.evaluate_script("document.querySelector(':modal') !== null")
    click_button "Turn bell off"
    assert_selector "[data-judge-bell=off]"
  end

  test "long names and a ruling of one long word stay inside the card and the window" do
    @miguel.update!(name: "Maria Fernanda de Albuquerque e Vasconcelos Monteiro")
    @teresa.update!(name: "Bartolomeu Constantino Figueiredo de Montalvão")
    sign_in_as(@miguel)
    each_width do |width|
      click_button "Consultar al juez principal"
      assert_equal 0, past_the_edge("dialog[open]"), "the window at #{width} px"
    end

    JudgeCalls::AskHead.call(call: @call, by: @miguel, ruling: "a" * 300)
    use_another_session
    sign_in_as(@teresa)
    each_width { |width| assert_equal 0, past_the_edge("[data-judge-call]"), "the card at #{width} px" }
  end

  private

  def judge(name, **)
    User.create!(name: name, email_address: "#{SecureRandom.hex(4)}@example.com", password: "password123")
      .tap { |user| EventStaff.create!(event: @event, user: user, role: "judge", **) }
  end

  def use_another_session = page.driver.browser.manage.delete_all_cookies

  def center(**)
    visit organizer_tournament_judge_calls_path(@event, **)
    assert_no_selector "turbo-cable-stream-source:not([connected])", visible: :all
  end

  def each_width
    [[1440, false], [360, true]].each do |width, mobile|
      page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: width, height: 900,
                                                                            deviceScaleFactor: 1, mobile: mobile)
      center(locale: "es")
      yield width
    end
  end

  # What reaches past the box, or past the screen.
  def past_the_edge(box)
    page.evaluate_script(<<~JS)
      (() => {
        const box = document.querySelector("#{box}");
        const right = Math.min(box.getBoundingClientRect().right, document.documentElement.clientWidth);
        return [...box.querySelectorAll("*")].filter((el) => el.checkVisibility() &&
          !el.closest("details:not([open]) > :not(summary)") && el.getBoundingClientRect().right > right + 0.5).length;
      })()
    JS
  end
end
