# frozen_string_literal: true

require "application_system_test_case"

# Player names (owner, 2026-12-22): with "Name / Discord" the Discord username is always read whole. On a phone it
# sits on its own line under the name (owner's pick after the first pictures, where a long name cut it off); from
# 640 px both stay on one line with the slash. Nothing scrolls sideways.
class PlayerNamesLookTest < ApplicationSystemTestCase
  HANDLE = "martinha.cedh_tournaments"
  PHONES = [[360, 780], [390, 844]].freeze

  # The first row with a Discord name: whether the name and the username share a line, and whether the username fits.
  PARTS = <<~JS
    (() => { const real = document.querySelector("[data-name-real]"), handle = document.querySelector("[data-name-handle]");
      const a = real.getBoundingClientRect(), b = handle.getBoundingClientRect();
      const box = handle.closest(".sx-name") || handle.parentElement, c = box.getBoundingClientRect();
      return { sameLine: Math.abs(a.top - b.top) < 2,
               handleFits: handle.scrollWidth <= handle.clientWidth + 1 && b.right <= c.right + 1 && b.bottom <= c.bottom + 1,
               text: handle.textContent,
               sideways: document.documentElement.scrollWidth - document.documentElement.clientWidth }; })()
  JS

  setup do
    @tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
    @tournament.update!(player_names: "both")
    @first = @tournament.event_participants.order(:created_at).first
    @first.player.user.update!(name: "Bartholomew Alexander Fitzgerald-Montgomery")
    @first.player.user.identities.create!(provider: "discord", uid: "77", name: HANDLE)
    round = @tournament.rounds.create!(type: SwissRound, number: 1)
    round.update!(published: true, started_at: Time.current)
    CreatePodsJob.perform_now(round.id) if round.pods.none?
  end

  teardown { page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride") }

  def pages = [play_standings_path(@tournament.slug), play_pairings_path(@tournament.slug)]

  test "on a phone the Discord name has its own line and is read whole" do
    PHONES.each do |width, height|
      use_phone_viewport(width: width, height: height)
      pages.each do |path|
        visit path
        assert_selector "[data-name-handle]"
        parts = page.evaluate_script(PARTS)
        assert_not parts["sameLine"], "#{path} at #{width}: the username is under the name"
        assert parts["handleFits"], "#{path} at #{width}: the username is not cut"
        assert_equal HANDLE, parts["text"]
        assert_equal 0, parts["sideways"], "#{path} at #{width}: nothing scrolls sideways"
      end
    end
  end

  test "a league's standings and tables do the same on a phone" do
    league = LeagueBuilder.build(players: 4, organizer: users(:organizer_user).event_organizer)
    league.update!(player_names: "both")
    league.event_participants.first.player.user.identities.create!(provider: "discord", uid: "78", name: HANDLE)
    use_phone_viewport(width: 360, height: 780)
    visit league_path(league, tab: "standings")
    assert_selector "[data-name-handle]"
    parts = page.evaluate_script(PARTS)
    assert_not parts["sameLine"]
    assert parts["handleFits"]
    assert_equal 0, parts["sideways"]
  end

  test "on a computer the name and the Discord name share one line with the slash" do
    page.current_window.resize_to(1280, 900)
    pages.each do |path|
      visit path
      assert_selector "[data-name-handle]"
      parts = page.evaluate_script(PARTS)
      assert parts["sameLine"], path
      assert parts["handleFits"], path
      assert_selector ".pn-sep", text: "/"
      assert_equal 0, parts["sideways"], path
    end
  end
end
