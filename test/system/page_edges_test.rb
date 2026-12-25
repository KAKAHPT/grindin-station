# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-24: one side margin on the whole site, 24 px on computers (the top bar's) and 16 px on phones, and one
# column for Home, the Road, a tournament, a league and Fair seats, so the page does not jump from one to another.
class PageEdgesTest < ApplicationSystemTestCase
  EDGES = <<~JS
    (selector) => {
      const box = [...document.querySelectorAll(selector)].find((e) => e.getBoundingClientRect().width > 0).getBoundingClientRect();
      return [box.left, document.documentElement.clientWidth - box.right];
    }
  JS

  HELD_BAND = <<~JS
    (() => {
      const bar = document.querySelector(".desk-bar"), box = bar.getBoundingClientRect();
      const band = getComputedStyle(bar, "::before"), wide = document.documentElement.clientWidth;
      window.scrollBy(400, 0);
      return [box.left + parseFloat(band.left), wide - box.right + parseFloat(band.right), window.scrollX];
    })()
  JS

  setup do
    @tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
    @league = leagues(:standard_league).tap { it.update!(play_mode: :open_tables, wager_percentage: 10) }
  end

  def edges(selector) = page.evaluate_script("(#{EDGES})(#{selector.to_json})")

  def assert_edges(margin, selector, at)
    left, right = edges(selector)
    assert_in_delta margin, left, 1, "#{selector} starts at #{margin} px on #{at}"
    assert_in_delta margin, right, 1, "#{selector} ends #{margin} px from the right on #{at}"
  end

  def columns
    { root_path => ".hc-org-in", road_path => ".rd-page > :last-child", fairness_path => ".fr-sum",
      play_event_path(@tournament.slug) => "main > *", league_path(@league.slug) => ".league-page" }
  end

  test "computer: the top bar, the list, its bar and the footer share the 24 px margin" do
    page.current_window.resize_to(1440, 960)
    visit events_path

    [".topbar-in > .topbar-brand", ".desk-bar", ".sf-grid"].each { assert_in_delta 24, edges(it).first, 1, it }
    [".desk-bar", ".sf-grid"].each { assert_in_delta 24, edges(it).last, 1, it }
  end

  test "computer: Home, the Road, a tournament, a league and Fair seats start and end on the same lines" do
    page.current_window.resize_to(1440, 960)
    columns.each do |path, selector|
      visit path
      side = (page.evaluate_script("document.documentElement.clientWidth") - 1120) / 2.0
      assert_edges side, selector, path
    end
  end

  test "phone: every one of them keeps 16 px, the footer too" do
    use_phone_viewport
    columns.each do |path, selector|
      visit path
      assert_edges 16, selector, path
      assert_edges 16, ".sf-grid", path
    end
  end

  # A held bar's glass band stopped at the page's column, short of the edges, under a top bar that reaches both.
  test "wide screen: the held bar's band goes from edge to edge, with nothing to scroll sideways" do
    sign_in_as(users(:player_one))
    page.current_window.resize_to(1920, 960)
    [events_path, circuits_path, organizers_path, my_events_path].each do |path|
      visit path
      page.execute_script("document.body.style.paddingBottom = '2000px'; window.scrollTo(0, 400)")
      assert_selector ".desk-bar[data-stuck]"
      left, right, sideways = page.evaluate_script(HELD_BAND)
      assert_operator left, :<=, 0.5, path
      assert_operator right, :<=, 0.5, path
      assert_equal 0, sideways, path
    end
  ensure
    page.current_window.resize_to(1280, 960)
  end
end
