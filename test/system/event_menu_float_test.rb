# frozen_string_literal: true

require "application_system_test_case"

class EventMenuFloatTest < ApplicationSystemTestCase
  TOPBAR = 57

  setup do
    @tournament = TournamentBuilder.build(players: 24, organizer: event_organizers(:standard_organizer))
    @tournament.rounds.create!(type: SwissRound, number: 1).update!(published: true, started_at: 1.hour.ago)
  end

  # Owner on a phone, 2026-12-15: after a pick from the menu the held bar covered the top of the page under it (the
  # league's search), the player's picture rising out of the bar was cut by the top bar, and the dark band behind the
  # bar ended in a hard line. The bar now floats: the picture whole, the page starting clear of the bar, the band
  # fading out with no line.
  FLOAT = <<~JS
    (() => {
      const bar = document.querySelector(".event-bar"), inner = bar.querySelector(".tabs-drawer-bar");
      const pic = bar.querySelector("[data-viewer-pic]");
      const band = getComputedStyle(bar, "::before");
      const content = document.querySelector("[data-tab-page] form, [data-tab-page] [data-league-standings], " +
                                             "main form[data-filter-bar], [data-standings-card]");
      return { pic: pic && pic.getBoundingClientRect().top, under: inner.getBoundingClientRect().bottom,
               content: content.getBoundingClientRect().top, line: band.borderBottomWidth,
               fade: band.webkitMaskImage || band.maskImage };
    })()
  JS

  def assert_bar_floats
    Timeout.timeout(3) { sleep 0.05 until page.evaluate_script("!!document.querySelector('.event-bar[data-stuck]')") }
    look = page.evaluate_script(FLOAT)
    assert_operator look["pic"], :>=, TOPBAR + 4, "the player's picture is whole (#{look})" if look["pic"]
    assert_operator look["content"], :>=, look["under"] + 12, "the page starts clear of the bar (#{look})"
    assert_no_hard_line(look)
  end

  def assert_no_hard_line(look)
    assert_equal "0px", look["line"], "the band has no hard line"
    assert_match(/gradient/, look["fade"], "the band fades out")
  end

  def pick_from_menu_bar(label)
    find("[data-tabs-drawer-open]").click
    within(".tabs-drawer") { click_link label }
    assert_selector "[data-tabs-drawer-here]", text: label
  end

  test "on a phone the held bar floats over the page: picture whole, page clear, no hard line" do
    league = LeagueBuilder.build(players: 5, organizer: users(:organizer_user).event_organizer)
    user = league.event_participants.first.player.user
    user.update!(password: "password123")
    use_phone_viewport(width: 390, height: 844)
    sign_in_as(user)
    visit league_path(league, tab: "about")
    pick_from_menu_bar(I18n.t("leagues.tabs.standings"))
    assert_selector "[data-tab-page=standings]"
    assert_bar_floats

    visit play_event_path(@tournament.slug)
    pick_from_menu_bar(I18n.t("play.nav.standings"))
    assert_bar_floats
  end
end
