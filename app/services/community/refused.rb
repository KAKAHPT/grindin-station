# frozen_string_literal: true

module Community
  # An invitation or a message that cannot go: too_many (players at once), day_limit (left: how many still can today),
  # not_yours (the organizer or the event is not the person's), event_closed (it takes no registrations or is over),
  # told (they have this very message already), nobody (none of them can get it) or text (empty or too long).
  class Refused < StandardError
    attr_reader :reason, :left

    def initialize(reason, left: 0)
      @reason = reason
      @left = left
      super(reason.to_s)
    end
  end
end
