# frozen_string_literal: true

require "test_helper"

# How an event names its players (owner, 2026-12-22): the account's name, the Discord name, or both; a player
# without Discord keeps the name; the real name stays for exports.
class PlayerNamesTest < ActiveSupport::TestCase
  setup do
    @event = TournamentBuilder.build(players: 3, organizer: event_organizers(:standard_organizer),
                                     state: :registration_open)
    @linked, @plain, @other = @event.event_participants.includes(player: :user).order(:created_at).to_a
    @linked.player.user.identities.create!(provider: "discord", uid: "111", name: "kakah")
    @other.player.user.identities.create!(provider: "google_oauth2", uid: "g1", name: "Google Name")
  end

  def names(mode)
    @event.update!(player_names: mode)
    Current.reset
    @event.event_participants.includes(player: :user).order(:created_at).map(&:name)
  end

  test "Name is the account's name, as before" do
    assert_equal [@linked, @plain, @other].map { |p| p.player.name }, names("name")
  end

  test "Discord shows the Discord name, the name for a player without Discord" do
    assert_equal ["kakah", @plain.player.name, @other.player.name], names("discord")
  end

  test "Name / Discord shows both, the name alone without Discord" do
    assert_equal ["#{@linked.player.name} / kakah", @plain.player.name, @other.player.name], names("both")
  end

  test "real_name is always the account's name" do
    @event.update!(player_names: "discord")
    Current.reset
    assert_equal @linked.player.name, @event.event_participants.find(@linked.id).real_name
  end

  test "a guest without an account keeps the guest name" do
    guest = @event.event_participants.create!(player: Player.create!(key: "guest-walkin1", guest_name: "Walk In"),
                                              event: @event, accepted_terms: true)
    @event.update!(player_names: "discord")
    Current.reset
    assert_equal "Walk In", guest.reload.name
  end

  test "the names are read once per event, not once per player" do
    @event.update!(player_names: "both")
    Current.reset
    rows = @event.event_participants.includes(player: :user).to_a
    queries = count_queries { rows.map(&:name) }
    assert_operator queries, :<=, 2
  end

  test "only name, discord and both are allowed" do
    @event.player_names = "nick"
    assert_not @event.valid?
    assert @event.errors.added?(:player_names, :inclusion, value: "nick")
  end

  test "exports always carry the account's name" do
    @event.update!(player_names: "discord")
    Current.reset
    real = @linked.player.name
    assert_includes Exports::Standings.call(@event), real
    assert_includes Exports::Melee.call(@event), real.split.first
    assert_not_includes Exports::Standings.call(@event), "kakah"
    assert_not_includes Exports::Melee.call(@event), "kakah"
  end

  test "the standings search finds a player by name or Discord name" do
    @event.update!(player_names: "discord")
    Current.reset
    rows = @event.event_participants.includes(player: :user).to_a
    helper = Object.new.extend(StandingsSearchHelper)
    assert_equal [@linked.id], helper.standings_matching(rows, "kakah").map(&:id)
    assert_equal [@linked.id], helper.standings_matching(rows, @linked.player.name).map(&:id)
  end

  private

  def count_queries(&block)
    count = 0
    counter = ->(*, payload) { count += 1 unless payload[:name] == "SCHEMA" || payload[:cached] }
    ActiveSupport::Notifications.subscribed(counter, "sql.active_record", &block)
    count
  end
end
