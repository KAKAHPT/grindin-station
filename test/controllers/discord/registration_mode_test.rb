# frozen_string_literal: true

require "test_helper"

# A league whose players register from Discord (registration_mode "discord") has no Register on the site.
class DiscordRegistrationModeTest < ActionDispatch::IntegrationTest
  setup do
    @league = LeagueBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                  state: :registration_open)
    @user = User.create!(name: "Nova", email_address: "nova-#{SecureRandom.hex(4)}@example.com",
                         password: "password123", confirmed_at: Time.current)
  end

  test "a league registered on Discord shows where to register and no Register button" do
    @league.update!(registration_mode: "discord")
    sign_in
    get league_path(@league)

    assert_select "[data-league-registration] [data-register-discord]"
    assert_select "[data-league-registration] form[data-registration=open]", count: 0
  end

  test "the site refuses a registration for a league registered on Discord" do
    @league.update!(registration_mode: "discord")
    sign_in
    post league_registration_path(@league), params: { accepted_terms: "1" }

    assert_redirected_to league_path(@league)
    assert_equal I18n.t("leagues.registration.registration_closed_here"), flash[:alert]
    assert_nil @league.event_participants.find_by(player: @user.player)
  end

  test "a league registered on the site keeps its Register button" do
    sign_in
    get league_path(@league)

    assert_select "[data-league-registration] form[data-registration=open]"
    assert_select "[data-register-discord]", count: 0
  end

  test "only site and discord are accepted" do
    @league.registration_mode = "elsewhere"
    assert_not @league.valid?
    assert_predicate @league, :registers_on_site?
  end

  test "the organizer picks the registration in the league settings" do
    league = leagues(:standard_league)
    post session_path,
         params: { session: { email_address: users(:organizer_user).email_address, password: "password123" } }
    get edit_organizer_league_path(league)
    assert_select "select[name='league[registration_mode]'] option[value=discord]"

    patch organizer_league_path(league), params: { league: { registration_mode: "discord" } }
    assert_equal "discord", league.reload.registration_mode
  end

  private

  def sign_in
    post session_path, params: { session: { email_address: @user.email_address, password: "password123" } }
  end
end
