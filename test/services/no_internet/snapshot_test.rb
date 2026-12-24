# frozen_string_literal: true

require "test_helper"

module NoInternet
  class SnapshotTest < ActiveSupport::TestCase
    setup do
      @event = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer),
                                       state: :registration_closed)
      @event.update!(state: "swiss")
    end

    # A new key here leaves the site with every copy: only what the pairing, the page and the paper need.
    test "exactly these things leave the site" do
      play_a_table
      copy = Snapshot.build(@event)

      assert_equal %w[event fingerprint participants rounds taken_at version], copy.keys.sort
      assert_equal %w[format id name pairing_mode points_bye points_draw points_loss points_win round_minutes seed state
                      swiss_rounds_count top_cut_round_minutes top_cut_size top_cut_timeout_rule type uneven_field],
                   copy["event"].keys.sort
      assert_equal [%w[dropped fixed_table id name]], copy["participants"].map { |row| row.keys.sort }.uniq
      round = copy["rounds"].first
      assert_equal %w[finished_at number pods published results started_at type], round.keys.sort
      assert_equal [%w[disputed extra_time number review_requested_at seats size]],
                   round["pods"].map { |row| row.keys.sort }.uniq
      assert_equal [%w[player type]], round["results"].map { |row| row.keys.sort }.uniq
    end

    test "nothing private is in it" do
      entry = @event.event_participants.first
      entry.update!(decklist: "https://moxfield.com/decks/secretdeck", commander: "Secret Commander", paid: true)
      waiting = @event.event_participants.create!(player_name: "On The List", accepted_terms: true, waitlisted: true)
      text = Snapshot.build(@event).to_json

      assert_not_includes text, "@" # every account here has an e-mail
      people = [entry.player_id, entry.player.user_id, waiting.id, waiting.name]
      ["secretdeck", "Secret Commander", *people].each { |secret| assert_not_includes text, secret }
    end

    test "players go by the name the event shows" do
      entry = @event.event_participants.first
      Identity.create!(user: entry.player.user, provider: "discord", uid: "1", name: "kakah")
      @event.update!(player_names: "discord")

      assert_equal "kakah", Snapshot.build(@event)["participants"].find { |row| row["id"] == entry.id }["name"]
    end

    test "it carries the site's own fingerprint, its hour and the version the engine reads" do
      travel_to Time.zone.local(2026, 12, 24, 15, 42) do
        copy = Snapshot.build(@event)
        assert_equal Fingerprint.of(@event), copy["fingerprint"]
        assert_equal "2026-12-24T15:42:00", copy["taken_at"].first(19)
        assert_equal Snapshot::VERSION, copy["version"]
      end
      assert_equal Snapshot::VERSION, Rails.root.join("offline/engine.rb").read[/^  VERSION = (\d+)/, 1].to_i
    end

    test "the number of questions does not grow with the field" do
      big = TournamentBuilder.build(players: 20, organizer: event_organizers(:standard_organizer),
                                    state: :registration_closed)
      big.update!(state: "swiss")
      assert_equal(queries { Snapshot.build(@event) }, queries { Snapshot.build(big) })
    end

    private

    def play_a_table
      round = @event.rounds.first
      Events::SubmitResultJob.perform_now(type: "Draw", event_participant: nil, round: round, pod: round.pods.first)
    end

    def queries(&block)
      count = 0
      counter = ->(*, payload) { count += 1 unless payload[:name] == "SCHEMA" || payload[:cached] }
      ActiveSupport::Notifications.subscribed(counter, "sql.active_record", &block)
      count
    end
  end
end
