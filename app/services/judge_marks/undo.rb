# frozen_string_literal: true

module JudgeMarks
  # Takes "Nobody at the table" back, whoever said it.
  class Undo
    def self.call(mark:, by:) = JudgeMarks.finish(mark, by: by)
  end
end
