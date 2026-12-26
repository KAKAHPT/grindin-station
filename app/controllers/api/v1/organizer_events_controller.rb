# frozen_string_literal: true

module Api
  module V1
    # GET /api/v1/organizers/:handle/events: an organizer's public tournaments and leagues that are not over yet,
    # soonest first (see Feeds::OrganizerEvents). The same events /events lists with ?organizer=:handle, so this is
    # public even while the organizer pages (/o/:handle) are paused. cedhpt.com reads it for its events grid.
    # GET /api/v1/organizers/:handle/leagues: the same list of their leagues only, latest start first, over ones
    # included (cedhpt.com's ECL Live page shows every month).
    # With a key, ?past=1 (and page) gives the ones that are over, newest first.
    # An unknown, anonymised or suspended organizer is not found.
    class OrganizerEventsController < BaseController
      LIMIT = 24
      LEAGUES_LIMIT = 100

      before_action :need_api_key, if: :past?
      before_action :set_organizer

      def index
        events = Event.public_of(@organizer).preload(cover_attachment: :blob)
        render_events(past? ? past(events) : events.not_over.order(:start_time).limit(LIMIT))
      end

      def leagues
        render_events(League.listed.where(event_organizer: @organizer).where.not(state: Event::HIDDEN_STATES)
          .preload(cover_attachment: :blob).order(start_time: :desc).limit(LEAGUES_LIMIT).to_a)
      end

      private

      def set_organizer
        @organizer = EventOrganizer.at_handle!(params.expect(:handle))
      end

      def render_events(events)
        render json: Feeds::OrganizerEvents.call(@organizer, events: events.to_a, base_url: request.base_url)
      end

      def past? = Features.on?(:api) && params[:past] == "1"

      def past(events) = events.over.order(start_time: :desc, id: :asc).page(params[:page]).per(LIMIT)
    end
  end
end
