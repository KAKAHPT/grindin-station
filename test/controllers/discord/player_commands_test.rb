# frozen_string_literal: true

require "test_helper"

# Who is who on Discord (the league from the server and channel, the person from their linked account, the roles
# from the signed payload) and the registration commands /register, /leave and /deck, through the signed endpoint.
class DiscordPlayerCommandsTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength -- one test per command and refusal
  include DiscordSigning

  GUILD = "555000000000000001"
  CHANNEL = "701"
  ROLE = "601"
  UID = "800000000000000001"
  DECK = "https://moxfield.com/decks/AbCdEf123"

  setup do
    @league = LeagueBuilder.build(players: 2, organizer: event_organizers(:standard_organizer),
                                  state: :registration_open)
    LeagueDiscordLink.create!(league: @league, guild_id: GUILD, guild_name: "cEDH Portugal", channel_id: CHANNEL,
                              channel_name: "liga-cedh", player_role_ids: [ROLE, "602"], staff_role_id: "603",
                              connected_at: Time.current)
    @user = users(:player_one)
    @user.identities.create!(provider: "discord", uid: UID, name: "kk")
  end

  test "a channel with no league says so" do
    reply = run_command("register", guild: "555000000000000009")

    assert_private reply
    assert_equal I18n.t("discord.refused.no_league.title"), embed(reply)["title"]
  end

  test "another channel of the server points to the league's channel" do
    reply = run_command("register", channel: "702")

    assert_equal I18n.t("discord.refused.wrong_channel.title"), embed(reply)["title"]
    assert_includes embed(reply)["description"], "<##{CHANNEL}>"
  end

  test "a Discord user without a linked account is sent to the account page, and nothing else" do
    reply = run_command("register", user_id: "800000000000000002")

    assert_equal I18n.t("discord.refused.not_linked.title"), embed(reply)["title"]
    button = reply.dig("data", "components", 0, "components", 0)
    assert_equal "http://www.example.com/account?section=links", button["url"]
    assert_not @league.event_participants.joins(:player).exists?(players: { user_id: @user.id })
  end

  test "without one of the league's roles the player is refused, with the roles listed" do
    reply = run_command("register", roles: ["999"])

    assert_equal I18n.t("discord.refused.no_role.title"), embed(reply)["title"]
    assert_includes embed(reply)["description"], "<@&#{ROLE}>"
    assert_includes embed(reply)["description"], "<@&602>"
    assert_nil participant
  end

  test "/register signs the player up as the site does, with the deck when given" do
    reply = run_command("register", options: { "deck" => DECK })

    assert_private reply
    assert_equal I18n.t("discord.register.done.title", league: @league.name), embed(reply)["title"]
    assert_predicate participant, :enrolled?
    assert_equal "https://moxfield.com/decks/AbCdEf123", participant.decklist
    assert_equal [], reply.dig("data", "allowed_mentions", "parse")
  end

  test "/register on a full league with a waiting list puts the player on it" do
    @league.update!(maximum_participants: 2, waitlist_enabled: true)

    reply = run_command("register")

    assert_predicate participant, :waitlisted?
    assert_equal I18n.t("discord.register.waitlisted.title", position: 1), embed(reply)["title"]
  end

  # Registration opens at a set time (2026-12-17): /register says it is not open yet, then works at that time.
  test "/register before the league's opening time is refused, then accepted at it" do
    opens = 2.days.from_now.change(sec: 0)
    @league.update!(registration_opens_at: opens)

    assert_equal I18n.t("flash.alert.registration_not_open_yet"), embed(run_command("register"))["description"]
    assert_nil participant

    travel_to(opens) { run_command("register") }
    assert_predicate participant, :enrolled?
  end

  test "/register is refused when the league takes no players, or twice" do
    @league.update_column(:state, League.states.fetch("draft")) # rubocop:disable Rails/SkipsModelValidations
    assert_equal I18n.t("flash.alert.registration_shut"), embed(run_command("register"))["description"]
    assert_nil participant

    @league.update_column(:state, League.states.fetch("registration_open")) # rubocop:disable Rails/SkipsModelValidations
    run_command("register")
    assert_equal I18n.t("flash.alert.already_enrolled"), embed(run_command("register"))["description"]
    assert_equal 1, @league.event_participants.joins(:player).where(players: { user_id: @user.id }).count
  end

  test "/register refuses a link that is not a Moxfield deck and signs nobody up" do
    reply = run_command("register", options: { "deck" => "https://example.com/deck" })

    assert_predicate embed(reply)["description"], :present?
    assert_nil participant
  end

  test "/leave before the start removes the registration" do
    run_command("register")

    reply = run_command("leave")

    assert_equal I18n.t("discord.leave.done", league: @league.name), embed(reply)["description"]
    assert_nil participant
  end

  test "/leave without a registration says so" do
    assert_equal I18n.t("discord.not_registered"), embed(run_command("leave"))["description"]
  end

  test "/deck saves the decklist, refuses a bad link and needs a registration" do
    assert_equal I18n.t("discord.not_registered"),
                 embed(run_command("deck", options: { "link" => DECK }))["description"]

    run_command("register")
    reply = run_command("deck", options: { "link" => DECK })
    assert_equal I18n.t("discord.deck.saved"), embed(reply)["description"]
    assert_equal "https://moxfield.com/decks/AbCdEf123", participant.decklist

    run_command("deck", options: { "link" => "not a deck" })
    assert_equal "https://moxfield.com/decks/AbCdEf123", participant.reload.decklist
  end

  test "the bot answers in English, whatever the language of the player's Discord" do
    reply = run_command("register", roles: ["999"], locale: "pt-BR")

    assert_equal I18n.t("discord.refused.no_role.title", locale: :en), embed(reply)["title"]
  end

  private

  def participant = @league.event_participants.joins(:player).find_by(players: { user_id: @user.id })

  def run_command(name, user_id: UID, roles: [ROLE], channel: CHANNEL, guild: GUILD, options: {}, locale: "en-US") # rubocop:disable Metrics/ParameterLists -- every field of a Discord interaction
    payload = { type: 2, id: "900000000000000001", application_id: "100000000000000001", token: "tok",
                guild_id: guild, channel_id: channel, locale: locale,
                member: { user: { id: user_id, username: "kk" }, roles: roles },
                data: { name: name, type: 1, options: options.map do |key, value|
                  { name: key, type: 3, value: value }
                end } }
    with_discord { post_interaction(payload) }
    assert_response :success
    response.parsed_body
  end

  def embed(reply) = reply.dig("data", "embeds", 0)

  def assert_private(reply)
    assert_equal 4, reply["type"]
    assert_equal 64, reply.dig("data", "flags")
  end
end
