# frozen_string_literal: true

require "application_system_test_case"

# An online league (owner, 2026-12-17) on a phone: the league form shows the registration and invite fields only
# once Online league is ticked; the league page says Online with the Discord server, and its registration box
# (another way: the description says how) stays inside the screen. Nothing scrolls sideways.
class LeagueOnlineLookTest < ApplicationSystemTestCase
  INVITE = "https://discord.gg/liga-online"
  PHONES = [[390, 844], [360, 780]].freeze

  setup { Features.switch!(:discord, false) }

  test "the league form shows the online fields only once Online league is ticked" do
    sign_in_as(users(:organizer_user))
    use_phone_viewport(width: 390, height: 844)
    visit edit_organizer_league_path(leagues(:standard_league))

    assert_selector "[data-league-online] input[name='league[online]']", visible: :all
    assert_no_selector "[data-league-online] input[name='league[discord_invite_url]']", visible: :visible
    assert_no_selector "[data-league-online] select[name='league[registration_mode]']", visible: :visible

    find("[data-league-online] input[type=checkbox][name='league[online]']").click
    assert_selector "[data-league-online] input[name='league[discord_invite_url]']", visible: :visible
    assert_selector "[data-league-online] select[name='league[registration_mode]']", visible: :visible
    assert_equal false, page.evaluate_script("document.documentElement.scrollWidth > innerWidth")
  end

  test "the online league page fits a phone and points to the description" do
    league = LeagueBuilder.build(players: 2, organizer: event_organizers(:standard_organizer),
                                 state: :registration_open, address: "Rua Augusta 10, Lisboa")
    league.update!(online: true, registration_mode: "other", discord_invite_url: INVITE,
                   description: "Sign up in the form pinned in our Discord.")
    sign_in_as(users(:player_five))

    PHONES.each do |width, height|
      use_phone_viewport(width: width, height: height)
      visit league_path(league, tab: "about")
      assert_selector "[data-about] [data-league-online-where]", text: "Online"
      assert_selector "[data-about] a[data-league-discord][href='#{INVITE}']"
      link = find("[data-register-elsewhere] a")
      box = page.evaluate_script(<<~JS)
        (() => { const r = document.querySelector("[data-register-elsewhere] a").getBoundingClientRect();
                 return [r.left, r.right, innerWidth, document.documentElement.scrollWidth]; })()
      JS
      assert_operator box[0], :>=, 0, "at #{width} px"
      assert_operator box[1], :<=, box[2], "at #{width} px"
      assert_operator box[3], :<=, box[2], "the page scrolls sideways at #{width} px"

      link.click
      assert_selector "#league-description", text: /form pinned in our Discord/
    end
  end
end
