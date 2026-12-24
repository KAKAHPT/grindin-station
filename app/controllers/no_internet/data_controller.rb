# frozen_string_literal: true

module NoInternet
  # What the emergency page asks and tells the site, as JSON: only signed in, and only the organizers and judges of that
  # event. Anybody else gets the same answer as for an event that does not exist. Every refusal has an "error" (a word
  # for the page) and a "message" (a sentence in the reader's language).
  class DataController < ApplicationController
    LIMIT = -> { refuse(:try_later, :too_many_requests) }

    before_action :never_stored
    before_action(if: -> { request.get? }) { @token_kept = session.key?(:_csrf_token) }
    after_action :leave_session, if: -> { request.get? }

    rescue_from(ActiveRecord::RecordNotFound) { json? ? refuse(:not_found, :not_found) : raise(it) }
    # The page was kept from another day: it asks for a new token (EventsController#show) and sends again.
    rescue_from(ActionController::InvalidAuthenticityToken) { refuse(:form_token, :unprocessable_content) }

    private

    # A program is asked to sign in with a word, a person with the page.
    def require_authentication
      resume_session || (json? ? refuse(:sign_in, :unauthorized) : request_authentication)
    end

    def json? = request.format.json? || request.media_type == "application/json"

    def refuse(error, status, **details)
      render json: { error: error, message: t("no_internet.errors.#{error}"), **details }, status: status
    end

    # Asked in the background, beside what the person presses on the site in another tab: the session it came with would
    # take the place of the one that has the sentence of that press (flash). Sent back only with a new form token.
    def leave_session = request.session_options[:skip] = @token_kept

    def never_stored = response.headers["Cache-Control"] = "no-store"

    # The event of the address, for its organizers and judges.
    def staffed_event
      @staffed_event ||= find_event { |event| event.is_a?(Tournament) && current_user.staff_role_for(event).in?(ROLES) }
    end

    def find_event
      event = Event.find(params.expect(:event_id))
      raise ActiveRecord::RecordNotFound unless yield(event)

      event
    end

    def hold_json(hold)
      return if hold.nil?

      { laptop: hold.laptop, number: hold.number, by: hold.user&.name, taken_at: hold.taken_at.iso8601(3),
        last_seen_at: hold.last_seen_at.iso8601(3) }
    end
  end
end
