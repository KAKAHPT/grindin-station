# frozen_string_literal: true

require "test_helper"

module Infractions
  # What a player already has in this event today, per category, and the guide's penalty for the next Warning.
  class RepeatsTest < ActiveSupport::TestCase
    setup do
      @event = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
      @round = @event.rounds.create!(type: SwissRound, number: 1)
      @pod = @round.pods.order(:number).first
      @player, @other = @pod.event_participants.first(2).map(&:player)
    end

    test "a player with nothing in the event has no repeat" do
      assert_empty repeats.all
      assert_nil repeats.for("slow_play")
    end

    test "a tournament error becomes a game loss at the second Warning" do
      first = give("slow_play", at: 2.minutes.ago)
      repeat = repeats.for("slow_play")

      assert_equal ["slow_play", 1, first, 2, "game_loss"],
                   [repeat.category, repeat.count, repeat.first, repeat.next_number, repeat.rule]
      assert_nil repeats.for("deck_problem"), "another category is counted apart"
    end

    test "a game play error becomes a game loss at the third Warning" do
      first = give("game_rule_violation", at: 5.minutes.ago)
      assert_equal [2, nil], numbers("game_rule_violation")

      give("game_rule_violation")
      assert_equal [3, "game_loss"], numbers("game_rule_violation")
      assert_equal first, repeats.for("game_rule_violation").first

      give("game_rule_violation")
      assert_equal [4, "game_loss"], numbers("game_rule_violation")
    end

    test "a failure to maintain the game state is counted and never becomes a game loss" do
      3.times { give("failure_to_maintain_game_state") }

      assert_equal [4, nil], numbers("failure_to_maintain_game_state")
    end

    test "minor unsporting conduct becomes a game loss at the second Warning" do
      give("minor")

      assert_equal [2, "game_loss"], numbers("minor")
    end

    test "a category whose usual penalty is not a Warning is counted with no rule" do
      %w[missed_trigger tardiness outside_assistance decklist_problem major cheating].each do |category|
        2.times { give(category) }

        assert_equal [3, nil], numbers(category), category
      end
    end

    test "the guide counts Warnings: another penalty is a repeat, with no rule by itself" do
      give("deck_problem", penalty: "game_loss")
      assert_equal [2, nil], numbers("deck_problem")
      assert_not repeats.for("deck_problem").only_warnings

      give("deck_problem")
      assert_equal [3, "game_loss"], numbers("deck_problem")
      assert_not repeats.for("deck_problem").only_warnings
    end

    test "another player's and another event's do not count" do
      give("slow_play", player: @other)
      elsewhere = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
      Infraction.create!(event: elsewhere, player: @player, kind: "tournament_errors", category: "slow_play",
                         description: "x")

      assert_empty repeats.all
    end

    test "a new day in the event's own zone starts again" do
      @event.update!(time_zone: "America/Los_Angeles")
      travel_to Time.utc(2027, 3, 10, 7, 30) do # 23:30 of the 9th there
        give("slow_play", at: 10.minutes.ago)
        assert_equal [2, "game_loss"], numbers("slow_play")
      end
      travel_to Time.utc(2027, 3, 10, 8, 30) do # 00:30 of the 10th
        assert_nil repeats.for("slow_play")
      end
    end

    private

    def repeats = Repeats.new(@event, @player)
    def numbers(category) = repeats.for(category).then { |repeat| [repeat.next_number, repeat.rule] }

    def give(category, penalty: "warning", player: @player, at: Time.current)
      kind = Infraction.kinds.key(Infraction.categories[category] / 100 * 100)
      Infraction.create!(event: @event, player: player, pod: @pod, kind: kind, category: category, penalty: penalty,
                         description: "x", created_at: at)
    end
  end
end
