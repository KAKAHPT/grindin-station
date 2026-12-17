# frozen_string_literal: true

require "application_system_test_case"

# Owner on a phone, 2026-12-17: in Organizer mode, going from Settings to Invitations, Staff, Judge Center…, the dark
# band behind the Menu bar blinked, and the bar sat tight under the top bar. A new page drew its held bar without its
# band, which then faded in (0.15 s), and a live refresh (the Judge Center's) could drop the held mark for a frame. The
# band now shows whole from the first frame and through a live refresh, here and on the event pages, which share the
# held bar; Organizer mode's bar sits 18 px under the top bar, as the event pages' does.
class OrganizerMenuBarHeldTest < ApplicationSystemTestCase
  TOPBAR = 57
  SAMPLER = <<~JS
    const selector = arguments[0];
    window.__band = [];
    window.__sampling = true;
    const old = document.querySelector(selector);
    if (old && arguments[1]) old.__old = true;
    (function sample() {
      const bar = document.querySelector(selector);
      if (bar && !bar.__old) {
        window.__band.push({ stuck: bar.hasAttribute("data-stuck"),
                             opacity: parseFloat(getComputedStyle(bar, "::before").opacity) });
      }
      if (window.__sampling) requestAnimationFrame(sample);
    })();
  JS
  GAP = <<~JS.freeze
    document.querySelector(".lg-tabs .tabs-drawer-bar").getBoundingClientRect().top - #{TOPBAR}
  JS

  setup do
    @tournament = TournamentBuilder.build(players: 24, organizer: event_organizers(:standard_organizer))
    @tournament.update!(invitation_only: true)
    use_phone_viewport(width: 390, height: 844)
  end

  def pick(label, bar: ".lg-tabs")
    find("[data-tabs-drawer-open]").click
    within(".tabs-drawer") { click_link label }
    assert_selector "[data-tabs-drawer-here]", text: label
    Timeout.timeout(3) { sleep 0.05 until page.evaluate_script("!!document.querySelector('#{bar}[data-stuck]')") }
    sleep 0.4 # a few frames after the page is in place
  end

  def assert_band_whole(label)
    samples = page.evaluate_script("window.__sampling = false, window.__band")
    assert samples.any?, "frames were sampled for #{label}"
    faded = samples.reject { |s| s["stuck"] && s["opacity"] >= 0.999 }
    assert_empty faded, "#{label}: the band was not whole in every frame (#{samples.first(6)})"
  end

  def each_pick(labels, bar: ".lg-tabs")
    labels.each do |label|
      page.execute_script(SAMPLER, bar, true)
      pick(label, bar: bar)
      assert_band_whole(label)
    end
  end

  test "going from tab to tab the held bar's band is whole from the first frame, never fading in" do
    sign_in_as users(:organizer_user)
    visit organizer_tournament_path(@tournament)
    pick(I18n.t("organizer.shell.tabs.settings"))
    each_pick(%w[invitations staff judge settings].map { |tab| I18n.t("organizer.shell.tabs.#{tab}") })
  end

  test "a league desk's tabs too" do
    sign_in_as users(:organizer_user)
    league = LeagueBuilder.build(players: 5, organizer: users(:organizer_user).event_organizer)
    visit organizer_league_path(league)
    pick(I18n.t("league_desk.tabs.players"))
    each_pick([I18n.t("league_desk.tabs.staff"), I18n.t("league_desk.tabs.players")])
  end

  test "a live refresh of the Judge Center keeps the held bar's band whole" do
    sign_in_as users(:organizer_user)
    visit organizer_tournament_path(@tournament)
    pick(I18n.t("organizer.shell.tabs.judge"))
    page.execute_script(SAMPLER, ".lg-tabs", false)
    page.execute_script(<<~JS)
      window.__morphed = 0;
      document.addEventListener("turbo:morph", () => { window.__morphed += 1 });
      Turbo.session.refresh(location.href);
    JS
    Timeout.timeout(5) { sleep 0.05 until page.evaluate_script("window.__morphed") >= 1 }
    sleep 0.4
    assert_band_whole("Judge Center refresh")
  end

  test "the event pages' held bar shows its band whole from the first frame too" do
    @tournament.update!(invitation_only: false)
    @tournament.rounds.create!(type: SwissRound, number: 1).update!(published: true, started_at: 1.hour.ago)
    visit play_event_path(@tournament.slug)
    pick(I18n.t("play.nav.standings"), bar: ".event-bar")
    each_pick([I18n.t("play.nav.pairings"), I18n.t("play.nav.standings")], bar: ".event-bar")
  end

  test "held, Organizer mode's bar sits 18 px under the top bar, as the event pages' does" do
    sign_in_as users(:organizer_user)
    visit organizer_tournament_path(@tournament)
    pick(I18n.t("organizer.shell.tabs.staff"))
    assert_in_delta 18, page.evaluate_script(GAP), 1.5

    league = LeagueBuilder.build(players: 5, organizer: users(:organizer_user).event_organizer)
    visit organizer_league_path(league)
    pick(I18n.t("league_desk.tabs.players"))
    assert_in_delta 18, page.evaluate_script(GAP), 1.5
  end

  test "held, the band reaches up to the top bar: nothing shows between them" do
    sign_in_as users(:organizer_user)
    visit organizer_tournament_path(@tournament)
    pick(I18n.t("organizer.shell.tabs.staff"))
    band_top = page.evaluate_script(<<~JS)
      (() => { const bar = document.querySelector(".lg-tabs");
               return bar.getBoundingClientRect().top + parseFloat(getComputedStyle(bar, "::before").top); })()
    JS
    assert_operator band_top, :<=, TOPBAR
  end
end
