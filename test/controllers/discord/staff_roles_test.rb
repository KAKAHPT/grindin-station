# frozen_string_literal: true

require "test_helper"

# A staff command from Discord needs the same role on Grindin as the organizer's page asks for the same action
# (LeaguesHelper::LEAGUE_DESK_ROLES): close and cut the organizer only, drop and add organizer or judge, cancel and
# fix also the scorekeeper; a caster nothing. Discord never gives more than the site.
class DiscordStaffRolesTest < ActionDispatch::IntegrationTest
  include DiscordLeague
  include DiscordSigning

  STAFF_ROLE = "603"
  ALLOWED = { "caster" => [], "scorekeeper" => %w[cancel fix], "judge" => %w[cancel fix drop add] }.freeze

  setup do
    stub_request(:any, %r{\Ahttps://discord\.com/api/}).to_return(status: 200,
                                                                  body: { id: "990000000000000001" }.to_json)
    @league = discord_league(players: 4)
  end

  test "each staff role may run from Discord only what it may on the organizer's page" do
    refusal = I18n.t("discord.refused.not_staff.text")
    ALLOWED.each_with_index do |(role, allowed), index|
      user = User.create!(name: "Staff #{role}", password: "password123", email_address: "#{role}-dc@example.com")
      EventStaff.create!(event: @league, user: user, role: role)
      user.identities.create!(provider: "discord", uid: discord_uid(20 + index), name: role)

      commands.each do |name, options|
        reply = staff(name, options, user: 20 + index)
        said = reply.dig("data", "embeds", 0, "description")
        if allowed.include?(name)
          assert_not_equal refusal, said, "#{role} may #{name}"
        else
          assert_equal refusal, said, "#{role} may not #{name}"
        end
      end
    end
    assert @league.reload.play?
  end

  test "a staff member without a desk role cannot press a /fix button" do
    user = User.create!(name: "Caster", password: "password123", email_address: "caster-dc@example.com")
    EventStaff.create!(event: @league, user: user, role: "caster")
    user.identities.create!(provider: "discord", uid: discord_uid(30), name: "caster")
    pod = LeagueBuilder.fill_table!(@league, @league.event_participants.order(:created_at).to_a)

    with_discord do
      post_interaction(discord_button("f:#{pod.id}:draw", user: 30, roles: [STAFF_ROLE]))
    end

    assert_equal I18n.t("discord.refused.not_staff.text"), response.parsed_body.dig("data", "embeds", 0, "description")
    assert_not pod.reload.finished?
  end

  private

  # Options that make no change for an allowed role either (a game that does not exist, a player not in Discord).
  def commands
    { "cancel" => { "table" => 99, "reason" => "x" }, "fix" => { "game" => 99 },
      "drop" => { "player" => discord_uid(77) }, "add" => { "player" => discord_uid(77) },
      "close" => {}, "cut" => {} }
  end

  def staff(name, options, user:)
    with_discord { post_interaction(discord_command(name, user: user, roles: [STAFF_ROLE], options: options)) }
    assert_response :success
    response.parsed_body
  end
end
