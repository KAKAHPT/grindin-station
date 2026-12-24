# frozen_string_literal: true

module NoInternet
  # What an action done without internet may say: these fields, each of its kind, and no other. offline/engine.rb loads
  # this same file and asks before it does anything, so whatever the computer accepts the site can read afterwards.
  # Plain Ruby only: there is no Rails there.
  module Actions
    include Shape

    MAX_ACTIONS = 5000 # far more than a real tournament has: a list too long could not be brought back
    MAX_ROUNDS = 40
    MAX_TABLES = 2000
    # Of the list itself, not of the action: its place in it and the tournament's code after it.
    NOTES = %w[n fingerprint].freeze
    # What each action says besides its name and hour, and what it may leave out.
    FIELDS = {
      "publish" => [%w[round]], "clock" => [%w[round]], "close" => [%w[round]], "undo_round" => [%w[round]],
      "cut" => [[]], "result" => [%w[round table type], %w[winner]], "drop" => [%w[player], %w[reason]],
      "undo_drop" => [%w[player]]
    }.freeze
    RESULTS = %w[Win Draw Advance].freeze

    private

    # Shape::Invalid with the name of the first field that is wrong.
    def action!(action) # rubocop:disable Metrics/AbcSize -- one line per field
      fail!("action") unless action.is_a?(Hash)
      required, optional = FIELDS.fetch(action["do"]) { fail!("do") }
      keys!(action, %w[do at] + required, NOTES + optional.to_a, what: "action")
      time(action)
      whole!(action["round"], 1..MAX_ROUNDS, "round") if action.key?("round")
      whole!(action["table"], 1..MAX_TABLES, "table") if action.key?("table")
      uuid!(action["player"], "player") if action.key?("player")
      one_of!(action["reason"], [nil, *EventParticipant::DROP_REASONS], "reason")
      result!(action) if action["do"] == "result"
    end

    # A draw has no winner; the others name one.
    def result!(action)
      one_of!(action["type"], RESULTS, "type")
      action["type"] == "Draw" ? one_of!(action["winner"], [nil], "winner") : uuid!(action["winner"], "winner")
    end

    def time(action)
      Time.iso8601(action["at"].is_a?(String) ? action["at"][0, 40] : fail!("at"))
    rescue ArgumentError
      fail!("at")
    end
  end
end
