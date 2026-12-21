# frozen_string_literal: true

require "application_system_test_case"

# Owner's review of 2026-12-21, on a computer: the league page's registration on the left and the Organizer on the
# right in one row (phones keep the Organizer first, then the registration); the organizer page's figures on the row
# of links, not on the banner beside the name.
class ReviewRound20261221Test < ApplicationSystemTestCase
  SIDE_BY_SIDE = <<~JS
    (() => {
      const box = (sel) => document.querySelector(sel).getBoundingClientRect();
      const reg = box("[data-league-registration]");
      const org = box("[data-event-organizer-card]");
      return { regLeft: reg.left, regTop: reg.top, regBottom: reg.bottom, orgLeft: org.left, orgTop: org.top, orgBottom: org.bottom };
    })()
  JS

  setup do
    @organizer = users(:organizer_user).event_organizer
    @league = LeagueBuilder.build(players: 4, organizer: @organizer, state: :registration_open)
  end

  test "computer: the registration sits left of the Organizer, level with it" do
    visit league_path(@league.slug, tab: "about")
    assert_selector "[data-league-top] [data-league-registration]"

    seen = page.evaluate_script(SIDE_BY_SIDE)
    assert_operator seen["regLeft"], :<, seen["orgLeft"], "the registration is on the left"
    assert_in_delta seen["regTop"], seen["orgTop"], 1, "both start on the same line"
  end

  test "computer: Sign in sits under its sentence, not by the Organizer" do
    visit league_path(@league.slug, tab: "about")
    assert_selector "[data-registration=sign_in] a"

    seen = page.evaluate_script(<<~JS)
      (() => {
        const box = (sel) => document.querySelector(sel).getBoundingClientRect();
        const text = box("[data-registration=sign_in] p"), link = box("[data-registration=sign_in] a");
        return { textBottom: text.bottom, textLeft: text.left, linkTop: link.top, linkLeft: link.left };
      })()
    JS
    assert_operator seen["linkTop"], :>=, seen["textBottom"], "Sign in is under the sentence"
    assert_in_delta seen["textLeft"], seen["linkLeft"], 1, "Sign in starts where the sentence starts"
  end

  test "computer: a registered player's own line and decklist sit left of the Organizer" do
    user = User.create!(name: "Linha Jogadora", email_address: "linha-#{SecureRandom.hex(4)}@example.com",
                        password: "password123", confirmed_at: Time.current)
    Registrations::Enroll.call(event: @league, player: user.player)
    sign_in_as(user)

    visit league_path(@league.slug, tab: "about")
    assert_selector "[data-league-top] [data-registration=enrolled]"

    seen = page.evaluate_script(SIDE_BY_SIDE)
    assert_operator seen["regLeft"], :<, seen["orgLeft"]
    assert_in_delta seen["regTop"], seen["orgTop"], 1
  end

  test "phone: the Organizer still comes first, the registration under it" do
    use_phone_viewport
    visit league_path(@league.slug, tab: "about")
    assert_selector "[data-league-registration]"

    seen = page.evaluate_script(SIDE_BY_SIDE)
    assert_operator seen["orgBottom"], :<=, seen["regTop"], "the Organizer is above the registration"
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
end
