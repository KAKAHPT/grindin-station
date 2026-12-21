# frozen_string_literal: true

require "test_helper"

# An online league (owner, 2026-12-17): the organizer marks it online and says how players register (the site, the
# league's Discord server or another way told in the description); the league page and its ticket say Online and
# show the way in.
class LeagueOnlineControllerTest < ActionDispatch::IntegrationTest
  INVITE = "https://discord.gg/liga-online"

  setup do
    @league = LeagueBuilder.build(players: 2, organizer: event_organizers(:standard_organizer),
                                  state: :registration_open, address: "Rua Augusta 10, Lisboa")
    @user = User.create!(name: "Nova", email_address: "nova-#{SecureRandom.hex(4)}@example.com",
                         password: "password123", confirmed_at: Time.current)
    Features.switch!(:discord, false)
  end

  test "the organizer marks a league online, registering in its Discord server" do
    sign_in users(:organizer_user)
    league = leagues(:standard_league)
    get edit_organizer_league_path(league)
    assert_select "[data-league-online] input[type=checkbox][name='league[online]']"
    assert_select "[data-league-online] select[name='league[registration_mode]'] option", 3
    assert_select "[data-league-online] input[name='league[discord_invite_url]']"

    patch organizer_league_path(league),
          params: { league: { online: "1", registration_mode: "discord", discord_invite_url: INVITE } }

    league.reload
    assert_predicate league, :online?
    assert_equal ["discord", INVITE], [league.registration_mode, league.discord_invite_url]
  end

  test "Discord without the invite is refused on the form" do
    sign_in users(:organizer_user)
    league = leagues(:standard_league)
    patch organizer_league_path(league), params: { league: { online: "1", registration_mode: "discord" } }

    assert_response :unprocessable_content
    assert_not_predicate league.reload, :online?
  end

  test "an online league says Online where the place goes and offers its Discord" do
    @league.update!(online: true, discord_invite_url: INVITE)

    get league_path(@league)
    assert_select "[data-about] [data-league-online-where]", text: /#{I18n.t('leagues.online.place')}/
    assert_select "[data-about] a[data-league-discord][href='#{INVITE}']"
    assert_select "[data-about] a[href*='google.com/maps']", 0
    assert_match I18n.t("leagues.online.place"), css_select(".evhead, [data-event-header]").text

    get events_path
    assert_select "[data-ticket-city]", text: I18n.t("leagues.online.place")
  end

  test "a league played in person keeps its address and map" do
    get league_path(@league)

    assert_select "[data-about] a[href*='google.com/maps']"
    assert_select "[data-league-online-where]", 0
    assert_select "[data-league-discord]", 0
  end

  test "registering in the Discord server: the box says so with Join, never the bot's /register" do
    @league.update!(online: true, registration_mode: "discord", discord_invite_url: INVITE)
    sign_in @user
    get league_path(@league)

    assert_select "[data-league-registration] [data-register-discord]",
                  text: /#{I18n.t('leagues.registration.on_discord_server')}/
    assert_select "[data-register-discord] a[data-discord-invite][href='#{INVITE}']"
    assert_select "[data-register-discord]", text: %r{/register}, count: 0
    assert_select "[data-discord-not-linked]", 0
    assert_select "[data-league-registration] form[data-registration=open]", 0
  end

  test "registering another way: the box points to the description and the site refuses a registration" do
    @league.update!(online: true, registration_mode: "other", description: "Sign up in our form.")
    sign_in @user
    get league_path(@league, tab: "tables")

    assert_select "[data-league-registration] [data-register-elsewhere]",
                  text: /#{I18n.t('leagues.registration.elsewhere')}/
    description = league_path(@league.slug, tab: "about", anchor: "league-description")
    assert_select "[data-register-elsewhere] a[href='#{description}']"
    assert_select "[data-league-registration] form[data-registration=open]", 0

    post league_registration_path(@league), params: { accepted_terms: "1" }
    assert_equal I18n.t("leagues.registration.not_here"), flash[:alert]
    assert_nil @league.event_participants.find_by(player: @user.player)

    get league_path(@league, tab: "about")
    assert_select "#league-description", text: /Sign up in our form/
  end

  test "an online league registering on the site keeps its Register button" do
    @league.update!(online: true, registration_mode: "site", discord_invite_url: INVITE)
    sign_in @user
    get league_path(@league)

    assert_select "[data-league-registration] form[data-registration=open]"
    assert_select "[data-register-discord], [data-register-elsewhere]", 0
  end

  private

  def sign_in(user)
    post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
  end
end
