# frozen_string_literal: true

require "test_helper"

# Staff commands need both sides: the staff role in Discord (signed payload) and a place on the league's staff on
# Grindin (its owner or event_staff). The staff commands come later; this pins the check they share.
class DiscordContextTest < ActiveSupport::TestCase
  GUILD = "555000000000000001"

  setup do
    @league = LeagueBuilder.build(players: 2, organizer: event_organizers(:standard_organizer))
    LeagueDiscordLink.create!(league: @league, guild_id: GUILD, channel_id: "701", player_role_ids: %w[601],
                              staff_role_id: "603", connected_at: Time.current)
    @owner = users(:organizer_user)
    @owner.identities.create!(provider: "discord", uid: "800000000000000001", name: "to")
  end

  test "the league's owner with the staff role passes for every staff command" do
    %i[run roster score].each { assert_nil context(%w[603]).refusal(it) }
  end

  test "a canceled league answers nobody and posts nothing" do
    @league.update_columns(state: League.states.fetch("canceled")) # rubocop:disable Rails/SkipsModelValidations

    assert_equal :no_league, context(%w[603]).refusal(:run)
    assert_not Discord.posting_to?(@league.reload)
    assert_empty context(%w[603]).other_channels
  end

  test "a kind the router does not know is an error, never a pass" do
    assert_raises(ArgumentError) { context(%w[603]).refusal(:staff) }
  end

  test "the staff role alone, without a place on the league's staff, is refused" do
    users(:player_two).identities.create!(provider: "discord", uid: "800000000000000002", name: "p2")

    assert_equal :not_staff, context(%w[603], uid: "800000000000000002").refusal(:score)
  end

  test "the league's owner without the staff role in Discord is refused" do
    assert_equal :not_staff, context(%w[601]).refusal(:run)
  end

  test "a judge of the league with the staff role passes" do
    judge = users(:player_three)
    @league.event_staff.create!(user: judge, role: "judge")
    judge.identities.create!(provider: "discord", uid: "800000000000000003", name: "j")

    assert_nil context(%w[603], uid: "800000000000000003").refusal(:roster)
    assert_equal :not_staff, context(%w[603], uid: "800000000000000003").refusal(:run)
  end

  test "a blocked account counts as not linked" do
    @owner.update_column(:blocked_at, Time.current) # rubocop:disable Rails/SkipsModelValidations

    assert_equal :not_linked, context(%w[603]).refusal(:score)
  end

  private

  def context(roles, uid: "800000000000000001")
    payload = { "guild_id" => GUILD, "channel_id" => "701",
                "member" => { "user" => { "id" => uid }, "roles" => roles } }
    Discord::Context.for(Discord::Interaction.new(payload, base_url: "https://example.com"))
  end
end
