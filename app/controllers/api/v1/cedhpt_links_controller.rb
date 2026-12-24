# frozen_string_literal: true

module Api
  module V1
    # cedhpt.com link, cedhpt.com's server side (owner, 2026-12-11; see CedhptLink). No session, cookie or CSRF,
    # never cached.
    #   POST   /api/v1/cedhpt_links/claim  {nonce}    → {token, player}  once, within 10 minutes of the confirmation
    #   GET    /api/v1/cedhpt_links/me     (Bearer)   → the linked player's totals and finished events
    #   DELETE /api/v1/cedhpt_links/me     (Bearer)   → unlinks (204)
    # A wrong or unknown nonce is 404, a wrong token 401: nothing tells which accounts exist. Every cedhpt.com
    # player comes through cedhpt.com's one server address, so the limit per address is generous.
    class CedhptLinksController < ApplicationController
      EVENTS = 30

      skip_before_action :require_authentication
      skip_forgery_protection
      skip_around_action :switch_locale
      rate_limit to: 300, within: 1.minute, by: -> { request.remote_ip },
                 with: -> { render json: { error: "rate_limited" }, status: :too_many_requests }
      before_action :no_store
      before_action :find_link!, only: %i[show destroy]

      def claim
        link, token = CedhptLink.claim!(params[:nonce])
        return render(json: { error: "not_found" }, status: :not_found) unless link

        render json: { token: token, player: player_json(link.user) }
      end

      def show
        rows = Profiles::History.call(user: @link.user)
        render json: { player: player_json(@link.user), linked_at: @link.claimed_at&.to_i,
                       summary: summary_json(Profiles::Summary.call(rows)),
                       events: rows.first(EVENTS).map { |row| event_json(row) } }
      end

      def destroy
        @link.destroy
        Audit.record(:cedhpt_unlinked, actor: @link.user, subject: @link.user, cedhpt_name: @link.cedhpt_name,
                                       by: "cedhpt.com")
        head :no_content
      end

      private

      def no_store
        response.headers["Cache-Control"] = "no-store"
      end

      def find_link!
        @link = CedhptLink.for_token(request.authorization.to_s[/\ABearer (\S+)\z/, 1])
        render json: { error: "unauthorized" }, status: :unauthorized unless @link
      end

      # id: who they are in a league's live feed (Feeds::LeagueLive players), so cedhpt.com adds their ECL games.
      def player_json(user)
        { id: user.player&.id, name: user.name, handle: user.handle.presence,
          profile_url: (profile_url(handle: user.handle) if user.handle.present?) }
      end

      def summary_json(summary)
        { events: summary.events, top_cuts: summary.top_cuts, wins: summary.wins, top4: summary.top4,
          record: summary.record, win_rate: summary.win_rate, conversion_rate: summary.conversion_rate }
      end

      def event_json(row)
        { name: row.event.name, url: event_url_of(row.event), kind: row.kind, start: row.event.start_time&.to_i,
          position: row.position, players: row.participants, record: [row.wins, row.losses, row.draws],
          made_cut: row.made_cut, commander: row.commander.presence }
      end

      def event_url_of(event)
        event.is_a?(League) ? league_url(event.slug) : play_event_url(slug: event.slug)
      end
    end
  end
end
