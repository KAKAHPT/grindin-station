# frozen_string_literal: true

require "test_helper"

# The league's Discord tab (organizer only): add the bot to a server, then pick the channel, the roles that may
# play (one or more), the staff role and the rest. Every id saved must be one Discord lists for that server.
class OrganizerLeagueDiscordTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength -- the whole connect flow and its refusals
  include DiscordSigning

  API = "https://discord.com/api/v10"
  GUILD = "555000000000000001"
  ROLES = [{ id: GUILD, name: "@everyone", position: 0, managed: false },
           { id: "601", name: "Liga", position: 3, managed: false },
           { id: "602", name: "Liga Iniciados", position: 2, managed: false },
           { id: "603", name: "Staff", position: 4, managed: false },
           { id: "604", name: "Grindin Station", position: 5, managed: true }].freeze
  CHANNELS = [{ id: "701", name: "liga-cedh", type: 0, position: 1 },
              { id: "702", name: "geral", type: 0, position: 0 },
              { id: "703", name: "Voz", type: 2, position: 2 }].freeze

  setup do
    @organizer = users(:organizer_user)
    @league = LeagueBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                  state: :registration_open)
    stub_request(:get, "#{API}/guilds/#{GUILD}/roles").to_return(status: 200, body: ROLES.to_json)
    stub_request(:get, "#{API}/guilds/#{GUILD}/channels").to_return(status: 200, body: CHANNELS.to_json)
  end

  test "Add to Discord sends the organizer to Discord's authorize page with a signed state" do
    sign_in(@organizer)
    discord { get connect_organizer_league_discord_path(@league) }

    assert_response :redirect
    url = URI(response.location)
    query = Rack::Utils.parse_query(url.query)
    assert_equal "discord.com", url.host
    assert_equal "/oauth2/authorize", url.path
    assert_equal "bot applications.commands", query["scope"]
    assert_equal "100000000000000001", query["client_id"]
    assert_equal "code", query["response_type"]
    assert_equal organizer_discord_callback_url, query["redirect_uri"]
    assert_equal({ league_id: @league.id, user_id: @organizer.id }, Discord::InstallState.verify(query["state"]))
  end

  test "the callback with a good state saves the server from Discord's own answer and opens the tab" do
    sign_in(@organizer)
    state = Discord::InstallState.sign(league: @league, user: @organizer)
    token = stub_request(:post, "#{API}/oauth2/token")
      .to_return(status: 200, body: { access_token: "x", guild: { id: GUILD, name: "cEDH Portugal" } }.to_json)

    # guild_id in the address is ignored: the server is the one Discord names for the code.
    discord { get organizer_discord_callback_path(code: "abc", state: state, guild_id: "999") }

    assert_requested token
    assert_redirected_to organizer_league_path(@league, tab: "discord")
    link = @league.reload.discord_link
    assert_equal GUILD, link.guild_id
    assert_equal "cEDH Portugal", link.guild_name
    assert_equal @organizer, link.connected_by
    assert AuditEvent.exists?(action: "league_discord_connected", event_id: @league.id)
  end

  test "a bad, old or someone else's state is refused and saves nothing" do
    sign_in(@organizer)
    discord do
      get organizer_discord_callback_path(code: "abc", state: "forged")
      assert_redirected_to organizer_leagues_path
      travel_to 11.minutes.from_now do
        state = Discord::InstallState.sign(league: @league, user: @organizer)
        travel 11.minutes
        get organizer_discord_callback_path(code: "abc", state: state)
      end
      state = Discord::InstallState.sign(league: @league, user: users(:player_one))
      get organizer_discord_callback_path(code: "abc", state: state)
    end

    assert_nil @league.reload.discord_link
    assert_not_requested :post, "#{API}/oauth2/token"
  end

  test "the tab lists the server's text channels and roles, and saves several player roles" do
    connect!
    sign_in(@organizer)
    discord { get organizer_league_path(@league, tab: "discord") }

    assert_select "[data-league-discord]" do
      assert_select "select[name='league_discord_link[channel_id]'] option", text: "#liga-cedh"
      assert_select "select[name='league_discord_link[channel_id]'] option", text: "#Voz", count: 0
      assert_select "input[type=checkbox][name='league_discord_link[player_role_ids][]']", count: 4
      assert_select "input[type=checkbox][name='league_discord_link[player_role_ids][]'][value='604']", count: 0
      assert_select "[name='league_discord_link[language]']", count: 0 # the bot speaks English
    end

    discord { patch organizer_league_discord_path(@league), params: { league_discord_link: settings } }

    assert_redirected_to organizer_league_path(@league, tab: "discord")
    link = @league.reload.discord_link
    assert_equal %w[601 602], link.player_role_ids
    assert_equal "701", link.channel_id
    assert_equal "liga-cedh", link.channel_name
    assert_equal "603", link.staff_role_id
    assert_equal "daily", link.standings_post
    assert_not link.convoke
    assert_equal "https://discord.gg/cedhpt", link.invite_url
    assert AuditEvent.exists?(action: "league_discord_changed", event_id: @league.id)
  end

  test "no player role, an id the server does not list or a bad invite link is refused" do
    connect!
    sign_in(@organizer)

    discord do
      patch organizer_league_discord_path(@league), params: { league_discord_link: settings(player_role_ids: [""]) }
    end
    assert_equal I18n.t("league_discord.refused.player_roles_blank"), flash[:alert]

    discord do
      patch organizer_league_discord_path(@league),
            params: { league_discord_link: settings(player_role_ids: %w[601 999]) }
    end
    assert_equal I18n.t("league_discord.refused.unknown_ids"), flash[:alert]

    discord do
      patch organizer_league_discord_path(@league), params: { league_discord_link: settings(channel_id: "703") }
    end
    assert_equal I18n.t("league_discord.refused.unknown_ids"), flash[:alert]

    discord { patch organizer_league_discord_path(@league), params: { league_discord_link: settings(invite_url: "https://evil.example/x") } }
    assert_predicate flash[:alert], :present?

    assert_empty @league.reload.discord_link.player_role_ids
  end

  test "a channel another league uses is refused" do
    other = LeagueBuilder.build(players: 4, organizer: event_organizers(:standard_organizer), state: :registration_open)
    LeagueDiscordLink.create!(league: other, guild_id: GUILD, guild_name: "cEDH Portugal", channel_id: "701",
                              channel_name: "liga-cedh", player_role_ids: %w[601], connected_at: Time.current)
    connect!
    sign_in(@organizer)

    discord { patch organizer_league_discord_path(@league), params: { league_discord_link: settings } }

    assert_equal I18n.t("league_discord.refused.channel_taken"), flash[:alert]
    assert_nil @league.reload.discord_link.channel_id
  end

  test "Disconnect ends the link, audited; Add to Discord shows again" do
    connect!
    sign_in(@organizer)

    discord { delete organizer_league_discord_path(@league) }

    assert_redirected_to organizer_league_path(@league, tab: "discord")
    assert_nil @league.reload.discord_link
    assert_predicate LeagueDiscordLink.find_by(league: @league).disconnected_at, :present?
    assert AuditEvent.exists?(action: "league_discord_disconnected", event_id: @league.id)
    discord { get organizer_league_path(@league, tab: "discord") }
    assert_select "[data-league-discord] a[data-discord-add]"
  end

  test "a judge of the league has no Discord tab and no Discord action" do
    judge = users(:player_two)
    @league.event_staff.create!(user: judge, role: "judge")
    connect!
    sign_in(judge)

    discord { get organizer_league_path(@league, tab: "discord") }
    assert_select "[data-league-discord]", count: 0
    assert_select "a[href=?]", organizer_league_path(@league, tab: "discord"), count: 0

    discord do
      get connect_organizer_league_discord_path(@league)
      assert_redirected_to organizer_root_url
      patch organizer_league_discord_path(@league), params: { league_discord_link: settings }
      assert_redirected_to organizer_root_url
      delete organizer_league_discord_path(@league)
      assert_redirected_to organizer_root_url
    end
    assert_nil @league.reload.discord_link.channel_id
  end

  private

  def settings(**overrides)
    { channel_id: "701", player_role_ids: %w[601 602], staff_role_id: "603",
      standings_post: "daily", convoke: "0", invite_url: "https://discord.gg/cedhpt" }.merge(overrides)
  end

  def connect!
    LeagueDiscordLink.create!(league: @league, guild_id: GUILD, guild_name: "cEDH Portugal",
                              connected_by: @organizer, connected_at: Time.current)
  end

  def discord(&block)
    with_env(ENV_VALUES.merge("DISCORD_CLIENT_SECRET" => "client-secret"), &block)
  end

  def sign_in(user)
    post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
  end
end
