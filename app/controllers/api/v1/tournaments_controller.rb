# frozen_string_literal: true

module Api
  module V1
    # With a key: GET /api/v1/tournaments, every finished cEDH tournament anyone can see, whoever organized it, for sites
    # of statistics (EDHTop16; owner, 2026-12-27). since (epoch seconds or ISO 8601) leaves out what did not change from
    # then on; ten a page, the latest change first, so what changes between two pages is told twice and never missed.
    # The document for who reads it is docs/api/tournaments.openapi.yaml.
    class TournamentsController < BaseController
      PER_PAGE = 10

      before_action :need_api_key

      def index
        since = moment(params[:since].to_s)
        return render(json: { error: "bad_since" }, status: :bad_request) if since == :bad

        list = since ? finished.where("#{Feeds::LAST_CHANGE} >= ?", since) : finished
        page = [params[:page].to_i, 1].max
        # An event that shows Discord names reads them once, ten a page at most.
        rows = Prosopite.pause { Feeds::Tournaments.call(page_of(list, page), base_url: request.base_url) }
        render json: { page: page, pages: list.count.fdiv(PER_PAGE).ceil, tournaments: rows }
      end

      private

      # With its final positions, which are written right after the state.
      def finished
        Tournament.listed.visible_of_both.where(state: "finished", format: "multiplayer")
          .where(id: EventParticipant.where(final_position: 1).select(:event_id))
      end

      def page_of(list, page)
        list.select("events.*", "#{Feeds::LAST_CHANGE} AS last_change").order(last_change: :desc, id: :asc)
          .limit(PER_PAGE).offset((page - 1) * PER_PAGE)
      end

      # Nil without one; :bad when it is no moment, or one still to come (milliseconds, most likely).
      def moment(text)
        return if text.empty?

        time = text.match?(/\A\d{1,11}\z/) ? Time.zone.at(text.to_i) : Time.find_zone!("UTC").iso8601(text)
        time > 1.day.from_now ? :bad : [time, Time.zone.at(0)].max
      rescue ArgumentError
        :bad
      end
    end
  end
end
