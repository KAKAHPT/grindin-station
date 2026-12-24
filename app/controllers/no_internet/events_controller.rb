# frozen_string_literal: true

module NoInternet
  # What the computer needs to know before it sends anything: who is signed in, a fresh form token, the site's clock,
  # who holds the event and the code of the site's version. copy: the tournament itself, to go on without internet.
  class EventsController < DataController
    rate_limit to: 240, within: 1.minute, by: -> { current_user&.id || request.remote_ip }, with: LIMIT

    def show
      render json: status_json(staffed_event)
    end

    def copy
      event = staffed_event
      return refuse(:not_running, :unprocessable_content) unless NoInternet.fits?(event)

      render json: status_json(event).merge(copy: Snapshot.build(event))
    end

    private

    # time: the page's clock offset is this minus its own, in milliseconds (Log "clock").
    def status_json(event)
      { event_id: event.id, name: event.name, state: event.state, fits: NoInternet.fits?(event),
        module_on: NoInternet.on?, time: Time.current.iso8601(3), token: form_authenticity_token,
        engine: Bundle.digest, fingerprint: Fingerprint.of(event),
        hold: hold_json(Hold.standing.find_by(event: event)) }
    end
  end
end
