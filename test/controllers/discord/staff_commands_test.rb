# frozen_string_literal: true

require "test_helper"

# The staff's commands (/cancel, /fix, /drop, /add, /close, /cut): only someone with the league's staff role in
# Discord who is also the league's staff on Grindin, each through the service the organizer's page uses, each
# audited with that person as the actor.
class DiscordStaffCommandsTest < ActionDispatch::IntegrationTest
  include DiscordLeague
  include DiscordSigning

  STAFF = 9
  STAFF_ROLE = "603"

  setup do
    stub_request(:any, %r{\Ahttps://discord\.com/api/}).to_return(status: 200,
                                                                  body: { id: "990000000000000001" }.to_json)
    @league = discord_league(players: 4)
    @players = @league.event_participants.order(:created_at).to_a
    @staff = users(:organizer_user)
    @staff.identities.create!(provider: "discord", uid: discord_uid(STAFF), name: "staff")
  end

  test "every staff command is refused without the staff role, or without being the league's staff on Grindin" do
    refusal = I18n.t("discord.refused.not_staff.text")
    commands.each do |name, options|
      assert_equal refusal, text(staff(name, options, roles: [DiscordLeague::ROLE])), "#{name} without the role"
      assert_equal refusal, text(staff(name, options, user: 1, roles: [DiscordLeague::ROLE, STAFF_ROLE])),
                   "#{name} from a player with the role"
    end
    assert @league.reload.play?
    assert_equal 4, @league.event_participants.where(dropped: false).count
    assert_equal 0, AuditEvent.where(action: "discord_staff_command").count
  end

  test "/cancel voids a table in play by its game number" do
    pod = LeagueBuilder.fill_table!(@league, @players)

    reply = staff("cancel", { "table" => pod.round.number, "reason" => "Wrong players" })

    assert_equal I18n.t("discord.staff.cancelled", game: pod.round.number), text(reply)
    assert_equal "cancelled", @league.league_tables.sole.state
    assert_audited "cancel", "league_table_cancel_decided"
  end

  test "/fix offers the four players and a draw, and the pick sets the game's result" do
    pod = LeagueBuilder.fill_table!(@league, @players)
    Results::Apply.call(pod: pod, type: "Win", winner: @players[0])

    reply = staff("fix", { "game" => pod.round.number })
    ids = reply.dig("data", "components").flat_map { it["components"] }.pluck("custom_id")
    assert_equal [*@players.map { "f:#{pod.id}:#{it.id}" }.sort, "f:#{pod.id}:draw"], ids.first(4).sort + [ids.last]

    answer = press("f:#{pod.id}:#{@players[2].id}")

    assert_equal 7, answer["type"]
    assert_equal @players[2], pod.reload.current_results.find { it.is_a?(Win) }.event_participant
    assert_audited "fix"
  end

  test "/fix on a game with a correction asked offers Keep and answers the request" do
    pod = LeagueBuilder.fill_table!(@league, @players)
    Results::Apply.call(pod: pod, type: "Win", winner: @players[0])
    table = @league.league_tables.sole
    Leagues::Tables::RequestCorrection.call(table: table, participant: @players[1], reason: "I won")

    ids = staff("fix", { "game" => pod.round.number }).dig("data", "components").flat_map { it["components"] }
    assert_includes ids.pluck("custom_id"), "f:#{pod.id}:keep"

    press("f:#{pod.id}:#{@players[1].id}")

    assert_equal "corrected", table.reload.correction_state
    assert_equal @players[1], pod.reload.current_results.find { it.is_a?(Win) }.event_participant
  end

  test "/drop takes a player out; /add puts a linked one in; an unlinked one is named" do
    reply = staff("drop", { "player" => discord_uid(2) })
    assert_equal I18n.t("league_desk.n_dropped", name: @players[1].name), text(reply)
    assert @players[1].reload.dropped
    assert_audited "drop", "participant_dropped"

    users(:player_five).identities.create!(provider: "discord", uid: discord_uid(5), name: "dc5")
    reply = staff("add", { "player" => discord_uid(5) })
    assert_equal I18n.t("discord.staff.added", name: users(:player_five).player.name), text(reply)
    # Not signed up by the player: the exports keep their e-mail out.
    assert_predicate @league.event_participants.find_by!(player: users(:player_five).player), :added_by_organizer?
    assert_audited "add"

    assert_equal I18n.t("discord.staff.not_linked"), text(staff("add", { "player" => discord_uid(7) }))
    assert_equal I18n.t("discord.staff.not_in_league"), text(staff("drop", { "player" => discord_uid(7) }))
  end

  test "/close closes the league and /cut makes the cut (or finishes it with nobody qualified)" do
    assert_equal I18n.t("league_desk.n_closing"), text(staff("close"))
    assert @league.reload.closed?

    assert_equal I18n.t("league_desk.n_finished"), text(staff("cut"))
    assert @league.reload.finished?
    assert_audited "close", "event_state_changed"
    assert_audited "cut"
    assert_equal I18n.t("league_desk.e_transition"), text(staff("cut"))
  end

  private

  def commands
    { "cancel" => { "table" => 1, "reason" => "x" }, "fix" => { "game" => 1 }, "drop" => { "player" => discord_uid(2) },
      "add" => { "player" => discord_uid(5) }, "close" => {}, "cut" => {} }
  end

  def staff(name, options = {}, user: STAFF, roles: [STAFF_ROLE])
    with_discord { post_interaction(discord_command(name, user: user, roles: roles, options: options)) }
    assert_response :success
    response.parsed_body
  end

  def press(custom_id)
    with_discord { post_interaction(discord_button(custom_id, user: STAFF, roles: [STAFF_ROLE])) }
    assert_response :success
    response.parsed_body
  end

  def text(reply) = reply.dig("data", "embeds", 0, "description")

  def assert_audited(command, service_action = nil)
    audited = AuditEvent.where(action: "discord_staff_command", actor_user: @staff, event: @league)
    assert audited.exists?(["data->>'command' = ?", command]), "#{command} audited"
    return unless service_action

    assert AuditEvent.exists?(action: service_action, actor_user: @staff, event: @league), service_action
  end
end
