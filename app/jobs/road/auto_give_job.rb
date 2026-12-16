# frozen_string_literal: true

module Road
  # Every hour (config/recurring.yml), in this order: a finished qualifier with an empty ticket and no deadline
  # (marked after the end) gets its 7 days and the notice; a qualifier not finished on the site whose last day has
  # passed gets the by-hand notice once; a finished qualifier past its deadline gets Grindin's pick. Nothing while
  # the module is off.
  class AutoGiveJob < ApplicationJob
    limits_concurrency to: 1, key: ->(*) { "road_auto_give" }

    def perform
      return unless Features.on?(:road)

      qualifiers.where(state: "finished", road_due_at: nil).find_each { |event| Due.start(event) }
      past_not_finished.find_each { |event| Due.tell_by_hand(event) }
      qualifiers.where(state: "finished", road_auto_given_at: nil, road_due_at: ..Time.current)
        .find_each { |event| Tickets::AutoGive.call(event) }
    end

    private

    # Listed qualifiers: a multiplayer tournament with tickets, not taken off, not a draft or canceled.
    def qualifiers
      Tournament.where(format: "multiplayer", road_excluded: false).where.not(road_ticket_count: nil)
        .where.not(state: Event::HIDDEN_STATES)
    end

    def past_not_finished
      qualifiers.where.not(state: "finished").where(road_notified_at: nil, date_tba: false)
        .where("COALESCE(events.end_time, events.start_time) < ?", Date.current.beginning_of_day)
    end
  end
end
