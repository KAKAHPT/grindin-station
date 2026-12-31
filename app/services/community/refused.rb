# frozen_string_literal: true

module Community
  # An invitation or a message that cannot go: too_many (players at once), day_limit (count: how many still can today),
  # not_yours (the organizer or the event is not the person's), event_closed (it takes no registrations or is over),
  # told (count players have this very message already), nobody (none of the count can get it) or text (empty or too
  # long).
  class Refused < StandardError
    attr_reader :reason, :count

    def initialize(reason, count: 0)
      @reason = reason
      @count = count
      super(reason.to_s)
    end
  end
end
