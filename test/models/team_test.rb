# frozen_string_literal: true

require "test_helper"

# A team's own address, its pictures, links and texts, and what follows a new name or its end.
class TeamTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  setup do
    @captain = users(:player_one)
    @team = Team.create!(name: "Mesa Quatro", owner: @captain)
    @team.memberships.create!(user: @captain, status: "accepted")
  end

  test "the address is made from the name, with a number when taken" do
    assert_equal "mesa-quatro", @team.slug
    assert_equal "mesa-quatro", @team.to_param
    assert_equal(%w[mesa-quatro-2 mesa-quatro-3], ["Mesa-Quatro", "Mesa_Quatro"].map { |name| slug_of(name) })
    assert_equal "liga-acores-1", slug_of("Liga Açores #1")
  end

  test "a name with no letter to keep still has an address" do
    assert_equal(%w[team team-2], ["!!!", "???"].map { |name| slug_of(name) })
  end

  test "a new name keeps the address" do
    @team.update!(name: "Lisbon Lords")
    assert_equal "mesa-quatro", @team.reload.slug
  end

  test "a new name reaches the accounts and ranking lines of who is in the team, and nobody else's" do
    asking = users(:player_two)
    @team.memberships.create!(user: asking, status: "requested")
    mine, other = [@captain, asking].map { |user| contribution_of(user) }

    @team.update!(name: "Lisbon Lords")

    assert_equal(["Lisbon Lords", nil], [@captain, asking].map { |user| user.reload.team })
    assert_equal(["Lisbon Lords", "Old"], [mine, other].map { |row| row.reload.team })
  end

  test "a new name asks for the rankings again: a rebuild at work has read the old one" do
    assert_enqueued_with(job: Rankings::RebuildJob) { @team.update!(name: "Lisbon Lords") }
  end

  test "another change leaves the accounts alone" do
    @captain.update_column(:team, "Typed") # rubocop:disable Rails/SkipsModelValidations
    assert_no_enqueued_jobs(only: Rankings::RebuildJob) { @team.update!(location: "Lisboa") }
    assert_equal "Typed", @captain.reload.team
  end

  test "town and sentence are tidied and limited" do
    @team.update!(location: "  Lisboa ", description: " Every Thursday.\r\n At night. ")
    assert_equal ["Lisboa", "Every Thursday. At night."], [@team.location, @team.description]
    @team.update!(location: " ", description: "")
    assert_equal [nil, nil], [@team.location, @team.description]

    @team.assign_attributes(location: "x" * 81, description: "x" * 301)
    assert_not @team.valid?
    assert @team.errors.added?(:location, :too_long, count: 80)
    assert @team.errors.added?(:description, :too_long, count: 300)
  end

  test "links as an organizer's: put right, in order, refused when they are no address" do
    @team.update!(links: { "x" => "", "instagram" => "instagram.com/mesa", "website" => "mesa.pt", "other" => "a.pt" })
    assert_equal [["website", "https://mesa.pt"], ["instagram", "https://instagram.com/mesa"]], @team.link_list

    @team.links = { "discord" => "mesa" }
    assert_not @team.valid?
    assert_equal ["Discord must be a full address starting with http:// or https://"], @team.errors.full_messages
  end

  test "a link has a limit" do
    @team.links = { "discord" => "https://discord.gg/#{'x' * 300}" }
    assert_not @team.valid?
    assert_equal ["Discord is too long (maximum is 300 characters)"], @team.errors.full_messages
  end

  test "logo and banner must be pictures" do
    @team.logo.attach(io: file_fixture("not-an-image.txt").open, filename: "a.txt", content_type: "text/plain")
    assert_not @team.valid?
    assert @team.errors.added?(:logo, :content_type)
  end

  test "a team that ends takes its pictures with it; one handed over keeps its page" do
    @team.logo.attach(io: file_fixture("cover1.jpg").open, filename: "logo.jpg", content_type: "image/jpeg")
    heir = @team.memberships.create!(user: users(:player_two), status: "accepted")
    @team.memberships.find_by!(user: @captain).destroy!
    @team.hand_over!
    assert @team.reload.owned_by?(heir.user)
    assert_equal "mesa-quatro", @team.slug

    heir.destroy!
    perform_enqueued_jobs { @team.hand_over! }
    assert_not Team.exists?(@team.id)
    assert_not ActiveStorage::Attachment.exists?(record_type: "Team")
  end

  private

  def slug_of(name) = Team.create!(name: name, owner: @captain).slug

  def contribution_of(user)
    RankingContribution.create!(player: user.player, event: events(:finished_tournament), season: 2026, team: "Old",
                                format: "multiplayer", field: 4)
  end
end
