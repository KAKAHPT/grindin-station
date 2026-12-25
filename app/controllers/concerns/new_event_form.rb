# frozen_string_literal: true

# The New tournament and New league forms: blank or a copy, and what is said once the event exists.
module NewEventForm
  extend ActiveSupport::Concern

  private

  # A new event's form: a copy of one of the organizer's own (?from=, Events::Copy), else blank, in the money and the
  # time zone of their country. From a circuit page (?circuit_id=) it starts in that circuit when it is the organizer's
  # own.
  def new_event(klass)
    source = copy_source(klass)
    event = source ? Events::Copy.build(source) : klass.new(**country_settings(current_user.country))
    event.circuit = own_circuit(params[:circuit_id] || event.circuit_id)
    event
  end

  def country_settings(country) = { currency: Event.currency_for(country), time_zone: EventZone.main(country) }

  def copy_source(klass)
    klass.find_by(id: params[:from], event_organizer: current_organizer) if params[:from].present?
  end

  # What creating the event did: on the site with registration open, open later, or out of the lists.
  def created_notice(event)
    key =
      if event.off_lists? then "event_created_unlisted"
      elsif event.registration_waiting? then "event_created_opens_later"
      else "event_created"
      end
    t("flash.notice.#{key}")
  end

  # Saved: a copy takes its source's cover (unless another was chosen), and the page says where the event stands.
  def event_created(event)
    Events::Copy.cover(copy_source(event.class), event)
    redirect_to [:organizer, event], notice: created_notice(event)
  end
end
