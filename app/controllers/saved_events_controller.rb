# frozen_string_literal: true

# Saved events (owner, 2026-12-09): the save button on an event's ticket, list row and page. Signed-in players
# only (a visitor is sent to sign in); drafts and canceled events answer 404. The answer redraws every save button
# of the event on the page.
class SavedEventsController < ApplicationController
  before_action :load_event

  def create
    current_user.saved_events.find_or_create_by!(event: @event)
  rescue ActiveRecord::RecordNotUnique
    nil
  ensure
    answer(saved: true) unless performed?
  end

  def destroy
    current_user.saved_events.where(event: @event).delete_all
    answer(saved: false)
  end

  private

  def load_event
    @event = Event.find(params[:event_id])
    raise ActiveRecord::RecordNotFound unless @event.class.visible.exists?(@event.id)
  end

  def answer(saved:)
    respond_to do |format|
      format.turbo_stream { render "saved_events/update", locals: { saved: saved } }
      format.html { redirect_back fallback_location: events_path }
    end
  end
end
