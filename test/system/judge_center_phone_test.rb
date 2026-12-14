# frozen_string_literal: true

require "application_system_test_case"

# The Judge Center on a phone (owner on an iPhone, 2026-12-14): a call card with a judge at the table ran past the
# screen's right edge (the clock, Start and +5 min cut off). Its list was a grid with an automatic column, which grew to
# the card's widest line (a long commander, kept on one line); the column is now the screen's width.
class JudgeCenterPhoneTest < ApplicationSystemTestCase
  LONG_COMMANDER = "Silas Renn, Seeker Adept / Rograkh, Son of Rohgahh and a very long companion"

  setup do
    @tournament = TournamentBuilder.build(players: 16, organizer: event_organizers(:standard_organizer))
    round = @tournament.rounds.create!(type: SwissRound, number: 1)
    round.update!(published: true, started_at: 5.minutes.ago)
    @pods = round.pods.order(:number).to_a
    @pods.first(2).each do |pod|
      pod.update!(extra_time: 2)
      pod.event_participants.last.update!(commander: LONG_COMMANDER)
    end
    JudgeCalls::Open.call(event: @tournament, pod: @pods[0], reason: "Rules question")
    JudgeCalls::Open.call(event: @tournament, pod: @pods[1], reason: "Missed trigger")
    JudgeCall.find_by!(pod_id: @pods[1].id).update!(status: "acknowledged", acknowledged_at: 1.minute.ago,
                                                    acknowledged_by_user_id: users(:organizer_user).id)
    use_phone_viewport(width: 390, height: 844)
    sign_in_as(users(:organizer_user))
    visit organizer_tournament_judge_calls_path(@tournament)
  end

  test "every call card, waiting or with a judge, stays inside the screen" do
    assert_selector "[data-judge-call=open]"
    assert_selector "[data-judge-call=acknowledged]"
    out = page.evaluate_script(<<~JS)
      [...document.querySelectorAll("[data-judge-call]")].map((card) => {
        const r = card.getBoundingClientRect();
        return [card.dataset.judgeCall, Math.round(r.left), Math.round(r.right)];
      }).filter(([, left, right]) => left < 0 || right > document.documentElement.clientWidth)
    JS
    assert_empty out, "cards past the screen: #{out.inspect}"
    assert_equal 390, page.evaluate_script("document.documentElement.scrollWidth")
  end

  # Organizer mode's Menu bar stays under the top bar while the page goes down; the cards went by behind it, readable
  # through its light glass (owner's screenshots, 2026-12-14). Held, it gets the event pages' dark band.
  test "the Menu bar held under the top bar hides what goes by behind it" do
    bar = find(".lg-tabs")
    assert_not bar[:"data-stuck"]
    page.execute_script("window.scrollTo(0, 700)")
    assert_selector ".lg-tabs[data-stuck]"
    read = <<~JS
      (() => { const bar = document.querySelector(".lg-tabs"), s = getComputedStyle(bar, "::before"), r = bar.getBoundingClientRect();
               return [s.content, s.backgroundColor, s.opacity, Math.round(r.top)]; })()
    JS
    band = nil
    # The band fades in (0.15 s): read it once it has.
    page.document.synchronize { (band = page.evaluate_script(read))[2] == "1" || raise(Capybara::ElementNotFound) }
    assert_not_equal "none", band[0], band.inspect
    alpha = band[1][/rgba?\([^)]*,\s*([\d.]+)\)/, 1]&.to_f || 1.0
    assert_operator alpha, :>=, 0.9, band.inspect
    assert_equal "1", band[2], band.inspect
  end
end
