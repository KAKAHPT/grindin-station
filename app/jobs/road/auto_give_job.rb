# frozen_string_literal: true

module Road
  # Every hour (config/recurring.yml), in this order: a finished qualifier with an empty ticket and no deadline
  # (marked after the end) gets its 7 days and the notice; a qualifier not finished on the site whose last day has
  # passed (and that is not being played) gets the by-hand notice once; a finished qualifier past its deadline gets
  # Grindin's pick. Only qualifiers with a ticket still empty are looked at; one that fails is reported and the others
  # go on. Nothing while the module is off.
  class AutoGiveJob < ApplicationJob
    limits_concurrency to: 1, key: ->(*) { "road_auto_give" }

    TICKETS_LEFT = "events.road_ticket_count > " \
                   "(SELECT COUNT(*) FROM road_tickets WHERE road_tickets.event_id = events.id)"

    def perform
      return unless Features.on?(:road)

      each_of(Due.qualifiers.where(state: "finished", road_due_at: nil)) { |event| Due.start(event) }
      each_of(past_not_finished) { |event| Due.tell_by_hand(event) }
      each_of(Due.qualifiers.where(state: "finished", road_auto_given_at: nil, road_due_at: ..Time.current)) do |event|
        Tickets::AutoGive.call(event)
      end
    end

    private

    def each_of(scope)
      scope.where(TICKETS_LEFT).find_each do |event|
        yield event
      rescue StandardError => e
        Rails.error.report(e, handled: true, context: { job: self.class.name, event_id: event.id })
      end
    end

    def past_not_finished
      Due.qualifiers.where.not(state: Event::ROAD_OPEN_STATES).where(road_notified_at: nil, date_tba: false)
        .where("COALESCE(events.end_time, events.start_time) < ?", Date.current.beginning_of_day)
    end
  end
end
