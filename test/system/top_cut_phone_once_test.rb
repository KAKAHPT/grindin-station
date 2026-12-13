# frozen_string_literal: true

require "application_system_test_case"

# Owner on a phone, 2026-12-13: a finished tournament's cut showed Top 16 and Finals twice, in the round buttons
# and in the bracket's tabs under the search, with the round's name once more beside them. The owner wants one row,
# the rounds through to the final: the round buttons name every stage, the bracket has no tabs of its own and the
# round's name is not repeated under the row on a phone. Computers are unchanged. Since the same day a phone shows one
# button that names the stage on show and lists every stage when opened.
class TopCutPhoneOnceTest < ApplicationSystemTestCase
  setup do
    @tournament = TournamentBuilder.build(players: 32, organizer: event_organizers(:standard_organizer),
                                          state: :single_elimination)
    @tournament.update_columns(swiss_rounds_count: 1, top_cut_size: 16) # rubocop:disable Rails/SkipsModelValidations
    @tournament.rounds.create!(type: SwissRound, number: 1)
    TournamentBuilder.play_round!(@tournament, winners: (1..8).index_with(0))
    [2, 3].each { |number| play_cut!(number) }
    @tournament.update_column(:state, "finished") # rubocop:disable Rails/SkipsModelValidations
  end

  test "on a phone the round button lists every stage, each cut stage named once" do
    use_phone_viewport(width: 390, height: 844)
    visit play_pairings_path(@tournament.slug)

    assert_no_selector "[data-round-selector]", visible: :visible
    assert_no_selector "[data-bracket-target=tabs]"
    assert_no_selector "[data-round-number]", visible: :visible
    find("[data-round-menu] summary").click
    within("[data-round-menu] nav") do
      assert_selector "a", text: "Round 1", visible: :visible
      assert_selector "a[data-cut-round]", count: 2, visible: :visible
    end
    ["Top 16", "Finals"].each { |name| assert_equal 1, visible_controls(name), "#{name} shows more than once" }

    find("[data-round-menu] a", text: "Top 16").click
    assert_selector "[data-round-menu] summary", text: "Top 16"
    assert_selector "[data-bracket-stage='2'] article[data-pairing-table]", count: 4, visible: :visible
    assert_no_selector "[data-bracket-stage='3'] article[data-pairing-table]", visible: :visible
  end

  # A live refresh morphs the page; the stage on show stays open (a morph used to drop its mark and hide every stage
  # on a phone).
  test "on a phone a live refresh keeps the stage on show" do
    use_phone_viewport(width: 390, height: 844)
    visit play_pairings_path(@tournament.slug, round: 2)
    assert_selector "[data-bracket-stage='2'] article[data-pairing-table]", count: 4, visible: :visible

    page.execute_script("Turbo.session.refresh(location.href)")
    sleep 0.6
    assert_selector "[data-bracket-stage='2'] article[data-pairing-table]", count: 4, visible: :visible
  end

  test "on a computer the round buttons still name the cut rounds" do
    visit play_pairings_path(@tournament.slug)

    assert_selector "[data-round-selector] a[data-cut-round]", count: 2, visible: :visible
    assert_selector "[data-round-number]", visible: :visible
    assert_no_selector "[data-round-menu]", visible: :visible
  end

  private

  # A published cut round, every table won from seat 1 and the round closed.
  def play_cut!(number)
    round = @tournament.rounds.create!(type: SingleEliminationRound, number: number)
    round.update!(published: true, started_at: 30.minutes.ago)
    round.reload.pods.each do |pod|
      pod.seatings.order(:order).each_with_index do |seating, i|
        (i.zero? ? Advance : Eliminated).create!(round: round, event_participant_id: seating.event_participant_id)
      end
    end
    round.update_columns(finished_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
  end

  # Visible links and buttons that read exactly `text`.
  def visible_controls(text)
    page.evaluate_script(<<~JS)
      [...document.querySelectorAll("a, button")].filter((el) => el.offsetParent !== null && el.textContent.trim() === #{text.to_json}).length
    JS
  end
end
