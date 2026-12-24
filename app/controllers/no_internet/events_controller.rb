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

      copy = Snapshot.build(event)
      status = status_json(event, fingerprint: copy["fingerprint"])
      render json: status.merge(copy: copy, page: Page.new(helpers).version)
    end

    private

    # time: the page's clock offset is this minus its own, in milliseconds (Log "clock"). ended: how the latest hold
    # that is over ended. brought: the list the site took last, so a computer that never heard the answer finds out that
    # the site has everything it did. page (of a copy): the version of the emergency page the site has now.
    def status_json(event, fingerprint: Fingerprint.of(event))
      { event_id: event.id, name: event.name, state: event.state, fits: NoInternet.fits?(event),
        module_on: NoInternet.on?, time: Time.current.iso8601(3), token: form_authenticity_token,
        engine: Bundle.digest, fingerprint: fingerprint,
        hold: hold_json(Hold.standing.find_by(event: event)), ended: ended_json(event),
        brought: Update.last_brought(event) }
    end

    def ended_json(event)
      Hold.where(event: event).where.not(released_at: nil).order(:number).last&.slice(:number, :release_reason)
    end
  end
end
