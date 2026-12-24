# frozen_string_literal: true

require "application_system_test_case"

# Owner's review of 2026-12-21, on a computer: the organizer page's figures on the row of links, not on the banner
# beside the name. The league page's registration was put on the left that day; since 2026-12-24 it is at the right of
# About, over the Organizer, as on a tournament's page (phones keep the Organizer first, then the registration).
class ReviewRound20261221Test < ApplicationSystemTestCase
  SIDE_BY_SIDE = <<~JS
    (() => {
      const box = (sel) => document.querySelector(sel).getBoundingClientRect();
      const reg = box("[data-league-registration]");
      const org = box("[data-event-organizer-card]");
      const about = box("[data-about]");
      return { regLeft: reg.left, regTop: reg.top, regBottom: reg.bottom, orgLeft: org.left, orgTop: org.top,
               orgBottom: org.bottom, aboutLeft: about.left, aboutRight: about.right, aboutTop: about.top, regRight: reg.right };
    })()
  JS

  MEASURES = <<~JS
    (() => {
      const box = (sel) => document.querySelector(sel).getBoundingClientRect();
      const about = box("[data-about]"), side = box("[data-league-registration], [data-registration].card");
      return [about.left, about.right, side.left, side.right, box(".evhead").top,
              getComputedStyle(document.querySelector(".event-tabs a")).paddingLeft];
    })()
  JS

  setup do
    @organizer = users(:organizer_user).event_organizer
    @league = LeagueBuilder.build(players: 4, organizer: @organizer, state: :registration_open)
  end

  test "computer: the registration is a card right of About, level with it, the Organizer under it" do
    visit league_path(@league.slug, tab: "about")
    assert_selector "[data-league-top] [data-league-registration] .card-title", text: /registration/i

    assert_right_of_about page.evaluate_script(SIDE_BY_SIDE)
  end

  # Owner, 2026-12-24: the same columns as the tournament's page, from 1024 px.
  test "computer: the league and the tournament share their columns, their tabs' room and the space over the card" do
    tournament = TournamentBuilder.build(players: 4, organizer: @organizer, state: :registration_open)
    page.driver.browser.manage.window.resize_to(1440, 900)
    visit league_path(@league.slug)
    league = page.evaluate_script(MEASURES)
    visit play_event_path(tournament.slug)
    assert_equal page.evaluate_script(MEASURES), league
  end

  test "computer: on Tables, Sign in sits under the count, not at the far right" do
    visit league_path(@league.slug, tab: "tables")
    assert_selector "[data-registration=sign_in] a", text: I18n.t("play.events.sign_in_to_enrol")

    seen = page.evaluate_script(<<~JS)
      (() => {
        const box = (sel) => document.querySelector(sel).getBoundingClientRect();
        const text = box("[data-tables-visitor] [data-counters]"), link = box("[data-registration=sign_in] a");
        return { textBottom: text.bottom, textLeft: text.left, linkTop: link.top, linkLeft: link.left };
      })()
    JS
    assert_operator seen["linkTop"], :>=, seen["textBottom"], "Sign in is under the count"
    assert_in_delta seen["textLeft"], seen["linkLeft"], 1, "Sign in starts where the count starts"
  end

  test "computer: a registered player's own line and decklist sit in the same place" do
    user = User.create!(name: "Linha Jogadora", email_address: "linha-#{SecureRandom.hex(4)}@example.com",
                        password: "password123", confirmed_at: Time.current)
    Registrations::Enroll.call(event: @league, player: user.player)
    sign_in_as(user)

    visit league_path(@league.slug, tab: "about")
    assert_selector "[data-league-top] [data-registration=enrolled]"

    assert_right_of_about page.evaluate_script(SIDE_BY_SIDE)
  end

  # Owner, 2026-12-25: as on a tournament, the way in first.
  test "phone: the registration comes first, the Organizer last" do
    use_phone_viewport
    visit league_path(@league.slug, tab: "about")
    assert_selector "[data-league-registration]"

    order = page.evaluate_script(SIDE_BY_SIDE).values_at("regTop", "aboutTop", "orgTop")
    assert_equal order.sort, order, "the registration, About, then the Organizer"
    overflow = page.evaluate_script("document.documentElement.scrollWidth - document.documentElement.clientWidth")
    assert_operator overflow, :<=, 0
  end

  test "computer: the organizer's figures sit on the row of links, at its right end" do
    @organizer.update!(links: { "youtube" => "https://youtube.com/@grindin",
                                "discord" => "https://discord.gg/grindin" })
    [768, 1024, 1440].each do |width|
      page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride",
                                      width: width, height: 900, deviceScaleFactor: 1, mobile: false)
      visit organizer_profile_path(@organizer.user.handle)
      assert_selector "[data-organizer-links] [data-organizer-link=youtube]"

      seen = page.evaluate_script(<<~JS)
        (() => {
          const box = (sel) => document.querySelector(sel).getBoundingClientRect();
          const stats = box("[data-organizer-stats]"), links = box("[data-organizer-links]"), name = box("[data-organizer-header] h1"),
                card = box("[data-organizer-header]");
          return { statsTop: stats.top, statsBottom: stats.bottom, statsLeft: stats.left, statsRight: stats.right,
                   linksMid: (links.top + links.bottom) / 2, linksRight: links.right, nameBottom: name.bottom, cardRight: card.right,
                   overflow: document.documentElement.scrollWidth - document.documentElement.clientWidth };
        })()
      JS
      assert_operator seen["statsTop"], :<, seen["linksMid"], "the figures share the links' row at #{width} px"
      assert_operator seen["statsBottom"], :>, seen["linksMid"], "the figures share the links' row at #{width} px"
      assert_operator seen["statsTop"], :>=, seen["nameBottom"], "the figures sit under the name at #{width} px"
      assert_operator seen["statsRight"], :<=, seen["cardRight"], "the figures stay inside the card at #{width} px"
      assert_operator seen["overflow"], :<=, 0, "the page scrolls sideways at #{width} px"
    end
  ensure
    page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
  end

  private

  def assert_right_of_about(seen)
    assert_operator seen["aboutRight"], :<, seen["regLeft"], "the registration is right of About"
    assert_in_delta seen["aboutTop"], seen["regTop"], 1, "both start on the same line"
    assert_operator seen["regBottom"], :<=, seen["orgTop"], "the Organizer is under the registration"
    assert_in_delta seen["regLeft"], seen["orgLeft"], 1, "in the same column"
  end
end
