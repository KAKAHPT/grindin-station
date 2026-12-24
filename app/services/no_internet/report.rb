# frozen_string_literal: true

module NoInternet
  # What the page says of an update (Update#report), as data:
  #   position     how many of the log's actions the site had already
  #   left         how many it had not, and in them: rounds (closed), tables (with a result), drops
  #   differences  Compare's list, or [{"kind"=>"refused", "do"=>…, "round"=>…}] for an action the site did not take
  #   overruled    [{"round"=>4, "table"=>2}], tables a phone had contested or called a judge to when they were closed
  #   held         (Update#answer!) the number of the hold made while it is written, when nobody had the event
  #   blocked      why this computer's version cannot be chosen (Played#problem): finished, canceled, players, …
  module Report
    def self.of(outcome, log:, blocked: nil) # rubocop:disable Metrics/AbcSize -- one value per line
      left = log.actions.drop(outcome.position || 0).group_by { |action| action["do"] }
      results = left.fetch("result", []).uniq { |action| action.values_at("round", "table") }
      { "position" => outcome.position, "left" => left.values.sum(&:size), "rounds" => left.fetch("close", []).size,
        "tables" => results.size, "drops" => left.fetch("drop", []).size, "differences" => outcome.differences,
        "overruled" => outcome.overruled, "blocked" => blocked }.compact
    end
  end
end
