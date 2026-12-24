# frozen_string_literal: true

module StreamKit
  # The page inside OBS (/stream/live) and its data. It has no account and no cookie: the kit's token comes after the #
  # of its address, which browsers never send, and then in a header. The token reads what the stream shows and says
  # which scene OBS is on (ping); it gives no orders.
  class LiveController < ApplicationController
    allow_unauthenticated_access
    skip_forgery_protection # no cookie is read here, so there is nothing to forge
    layout "stream_kit"
    rate_limit to: 300, within: 1.minute, only: %i[state ping caster_link], by: -> { request.remote_ip },
               with: -> { head :too_many_requests }
    before_action :find_kit, only: %i[state ping caster_link]
    before_action :never_kept, only: %i[state ping caster_link]
    content_security_policy(only: :caster) { |policy| policy.frame_src CasterLink::HOST }

    def show = nil

    # One caster at home, as a source of its own in OBS.
    def caster = nil

    def state
      render json: LiveState.new(@kit).to_h.merge(now: StreamKit.ms(Time.current), ticket: @kit.ticket)
    end

    def ping
      ObsReport.call(@kit, params.permit(:scene, :level, :version, :seq))
      head :no_content
    end

    # The address to open while this caster is remote; null: show nothing.
    def caster_link
      number = params[:number].to_i
      caster = Stage.of(@kit)["casters"][number - 1] if number.between?(1, Scenes::CASTERS.size)
      remote = caster && caster["source"] == "remote"
      render json: { url: (CasterLink.new(@kit, number).view_url if remote), ticket: @kit.ticket }
    end

    private

    # 401: this link was replaced by a new one; 410: the kit was taken away or its time is over.
    def find_kit
      @kit = Kit.for_overlay(request.headers["Authorization"].to_s.delete_prefix("Bearer "))
      return head(:unauthorized) unless @kit

      head :gone unless @kit.usable?
    end

    def never_kept = response.headers["Cache-Control"] = "private, no-store"
  end
end
