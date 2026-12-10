# frozen_string_literal: true

require "application_system_test_case"

# Top cut · Commanders · Cards on the Metagame tab (owner, 2026-12-10): they were links to the sections and sent the
# page to its bottom when the sections were short. They are tabs now: one panel at a time and the page stays put.
class MetagameTabsTest < ApplicationSystemTestCase
  setup do
    @event = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
    @event.update_columns(swiss_rounds_count: 1, top_cut_size: 0) # rubocop:disable Rails/SkipsModelValidations
    round = @event.rounds.create!(type: SwissRound, number: 1)
    round.update!(published: true, started_at: 1.hour.ago)
    TournamentBuilder.play_round!(@event, winners: { 1 => 0, 2 => 0 })
    entries = Feeds::Standings.ranked(@event, EventParticipant.standings_for(@event))
    entries.each_with_index { |entry, i| entry.update_columns(final_position: i + 1) } # rubocop:disable Rails/SkipsModelValidations
    @event.update_columns(state: Tournament.states[:finished]) # rubocop:disable Rails/SkipsModelValidations
  end

  # The short window is this test's own: the browser is shared, and a later test's dialog would not fit in it.
  teardown do
    page.driver.browser.manage.window.resize_to(1280, 960)
  end

  test "each tab shows its own panel and the page does not move" do
    page.driver.browser.manage.window.resize_to(1024, 560)
    visit play_metagame_path(@event.slug)

    assert_selector "[data-meta-panel=top]", visible: :visible
    assert_no_selector "[data-meta-panel=commanders]", visible: :visible
    assert_no_selector "[data-meta-panel=cards]", visible: :visible

    page.execute_script("window.scrollTo(0, 120)")
    before = page.evaluate_script("window.scrollY")
    assert_operator before, :>, 0, "the page is scrolled a little"

    %w[commanders cards top].each do |name|
      find("[data-meta-tabs] a[data-panel=#{name}]").click
      assert_selector "[data-meta-tabs] a.on[data-panel=#{name}][aria-current=true]"
      assert_selector "[data-meta-panel=#{name}]", visible: :visible
      assert_equal 1, all("[data-meta-panel]", visible: :visible).size
      assert_equal before, page.evaluate_script("window.scrollY"), "the page stays where it was (#{name})"
      assert_equal "", page.evaluate_script("location.hash"), "no jump to an anchor"
    end
  end
end
