# frozen_string_literal: true

# A league set up on Discord with real accounts (player_one..player_five), each linked to a Discord user
# (uid 80000000000000000N), for the bot's table and result tests.
module DiscordLeague
  GUILD = "555000000000000001"
  CHANNEL = "701"
  ROLE = "601"
  PLAYERS = %i[player_one player_two player_three player_four player_five].freeze

  # The message a request to Discord carried: its JSON body, or the payload_json part of a message sent with a
  # picture (multipart).
  def discord_payload(request)
    body = request.body.to_s.b
    json = body[/name="payload_json".*?\r\n\r\n(.*?)\r\n--grindin-/m, 1] || body
    JSON.parse(json.force_encoding("UTF-8"))
  end

  def discord_league(players: 5, **settings)
    league = LeagueBuilder.build(players: 0, organizer: event_organizers(:standard_organizer), **settings)
    LeagueDiscordLink.create!(league: league, guild_id: GUILD, guild_name: "cEDH Portugal", channel_id: CHANNEL,
                              channel_name: "liga-cedh", player_role_ids: [ROLE, "602"], staff_role_id: "603",
                              connected_at: Time.current)
    (1..players).map do |n|
      user = users(PLAYERS.fetch(n - 1))
      user.identities.create!(provider: "discord", uid: discord_uid(n), name: "dc#{n}")
      league.event_participants.create!(player: user.player, accepted_terms: true)
    end
    league.reload
  end

  def discord_uid(number) = format("8%017d", number)

  def discord_command(name, user: 1, roles: [DiscordLeague::ROLE], options: {}, locale: "en-US")
    { type: 2, id: "900000000000000001", application_id: "100000000000000001", token: "tok",
      guild_id: GUILD, channel_id: CHANNEL, locale: locale,
      member: { user: { id: discord_uid(user), username: "dc#{user}" }, roles: roles },
      data: { name: name, type: 1,
              options: options.map { |key, value| { name: key, type: value.is_a?(Integer) ? 4 : 3, value: value } } } }
  end

  def discord_button(custom_id, user: 1, roles: [DiscordLeague::ROLE], locale: "en-US")
    { type: 3, id: "900000000000000002", application_id: "100000000000000001", token: "tok",
      guild_id: GUILD, channel_id: CHANNEL, locale: locale,
      member: { user: { id: discord_uid(user), username: "dc#{user}" }, roles: roles },
      message: { id: "990000000000000001" }, data: { custom_id: custom_id, component_type: 2 } }
  end
end
