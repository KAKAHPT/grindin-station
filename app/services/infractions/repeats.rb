# frozen_string_literal: true

module Infractions
  # What a player already has in this event today, one Repeat per category, for the penalty form to say before
  # the next one. The guide starts the count again each day (the event's own). Only advice: nothing is refused.
  class Repeats
    # How many Warnings the guide lets pass before the next one is a Game Loss (Infraction Procedure Guide, sections 2,
    # 3 and 4.1), for the categories whose usual penalty is a Warning. Failure to maintain game state never becomes one.
    WARNINGS = {
      "looking_at_extra_cards" => 2, "hidden_card_error" => 2, "mulligan_procedure_error" => 2,
      "game_rule_violation" => 2, "slow_play" => 1, "deck_problem" => 1, "limited_procedure_violation" => 1,
      "communication_policy_violation" => 1, "marked_cards" => 1, "insufficient_shuffling" => 1, "minor" => 1
    }.freeze

    # first: the earliest infraction; only_warnings: none of them had another penalty; rule: the guide's penalty for the
    # next one, nil when it stays a Warning.
    Repeat =
      Data.define(:category, :count, :first, :only_warnings, :rule) do
        def next_number = count + 1
      end

    def initialize(event, player)
      @event = event
      @player = player
    end

    def for(category) = all.find { |repeat| repeat.category == category }
    def all = @all ||= today.group_by(&:category).map { |category, given| repeat(category, given) }

    private

    def today
      Infraction.where(event: @event, player: @player, created_at: Time.current.in_time_zone(@event.local_zone).all_day)
        .includes(:given_by, pod: { round: :event }).order(:created_at, :id)
    end

    def repeat(category, given)
      warnings = given.count(&:warning?)
      allowed = WARNINGS[category]
      Repeat.new(category: category, count: given.size, first: given.first,
                 only_warnings: warnings == given.size,
                 rule: ("game_loss" if allowed && warnings >= allowed))
    end
  end
end
