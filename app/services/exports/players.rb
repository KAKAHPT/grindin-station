# frozen_string_literal: true

module Exports
  # EventLink invite list: one column, no header, the player's reporting e-mail or, without one the
  # staff may read, the name. One line per player, also when two share a name.
  module Players
    def self.call(event)
      rows =
        CsvFile.participants(event).map do |participant|
          [participant.reporting_email || participant.real_name]
        end
      CsvFile.generate(nil, rows)
    end
  end
end
