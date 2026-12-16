# frozen_string_literal: true

module Road
  # The holders' deadline of a Road to Euro qualifier (owner, 2026-12-16): once it is finished with a ticket still
  # empty, its organizers have PICK_DAYS days to pick, told once by the bell.
  module Due
    extend self

    # Starts the deadline of a finished qualifier with an empty ticket and no deadline yet, and tells its organizers
    # unless they were already told (the by-hand notice). True when it set the deadline. Nothing while the module is
    # off or the event is not listed on the Road.
    def start(event)
      return false unless Features.on?(:road) && event.road_listed? && event.state.to_s == "finished"

      event.with_lock do
        next false unless due?(event)

        begin_deadline(event)
        true
      end
    end

    def due?(event) = event.road_due_at.nil? && event.road_tickets_left.positive?

    def begin_deadline(event)
      tell = event.road_notified_at.nil?
      event.update_columns(road_due_at: PICK_DAYS.days.from_now, # rubocop:disable Rails/SkipsModelValidations
                           road_notified_at: event.road_notified_at || Time.current)
      Notify.organizers(event, kind: "road_tickets_due", subject: event) if tell
    end

    # A qualifier not finished on the site whose last day has passed: its organizers are told once to fill the
    # holders in by hand (they get no deadline: Grindin knows no standings). True when it told them.
    def tell_by_hand(event)
      return false unless Features.on?(:road) && event.road_listed? && event.state.to_s != "finished"

      event.with_lock do
        next false unless event.road_notified_at.nil? && by_hand?(event)

        event.update_columns(road_notified_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
        Notify.organizers(event, kind: "road_tickets_by_hand", subject: event)
        true
      end
    end

    def by_hand?(event)
      event.road_last_day.present? && event.road_last_day < Date.current &&
        event.road_tickets_left.positive?
    end

    # Whole days left to pick, rounded up, never under 1.
    def days_left(event)
      [((event.road_due_at - Time.current) / 1.day).ceil, 1].max
    end
  end
end
