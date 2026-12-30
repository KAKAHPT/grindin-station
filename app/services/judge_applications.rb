# frozen_string_literal: true

# Judges applying to an event: Apply, Withdraw, Decide. Each refusal raises Refused with a key read from
# judge_applications.refused.<key>.
module JudgeApplications
  class Refused < StandardError; end

  extend self

  def refuse!(key) = raise(Refused, key)
end
