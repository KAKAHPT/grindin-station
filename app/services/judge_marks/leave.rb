# frozen_string_literal: true

module JudgeMarks
  # The judge leaves the table they were watching, or an organizer says they did.
  class Leave
    def self.call(mark:, by:)
      raise Refused, :not_yours unless mark.user_id == by.id || by.staff_role_for(mark.event) == "organizer"

      JudgeMarks.finish(mark, by: by)
    end
  end
end
