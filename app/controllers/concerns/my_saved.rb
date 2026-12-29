# frozen_string_literal: true

# The Saved tab of /my-events: the events and the circuits the viewer keeps.
module MySaved
  extend ActiveSupport::Concern

  private

  # How many events still to play the viewer is registered for, the Saved tab and the players counted on every event
  # of the page.
  # Also the events whose check-in is open and not done yet, soonest first, whatever the tab or the search: the
  # prompt at the top of the page (2026-12-13).
  def load_saved(events)
    @registered = (@running + @upcoming).count { |event| @participants[event.id]&.enrolled? }
    @saved = saved_events
    @saved_circuits = saved_circuits
    @enrolled = enrolled_counts(events + @saved)
    @check_ins = events.select { |event| @participants[event.id]&.check_in_waiting?(event) }.sort_by(&:start_time)
  end

  # The visible events the player saved and is not playing in (a dropped entry counts as not playing), not over,
  # soonest first.
  def saved_events
    scope = visible_events.where(id: current_user.saved_events.select(:event_id)).where.not(id: playing_in)
    ticket_preload(scope.not_over).order(:start_time)
      .limit(MyEventsController::LIMIT).to_a
  end

  def saved_circuits
    return [] unless Features.on?(:circuits)

    Circuit.where(id: current_user.saved_circuits.select(:circuit_id)).with_attached_banner
      .preload(event_organizer: :user).order(:name).limit(MyEventsController::LIMIT).to_a
  end

  def playing_in = @participants.select { |_, participant| participant.playing? }.keys

  # Each saved circuit's next event still to play, only where the list shows.
  def load_circuit_next
    @circuit_next = @saved_tab ? Circuits::CardFacts.next_events(@saved_circuits, visible_events.listed) : {}
  end
end
