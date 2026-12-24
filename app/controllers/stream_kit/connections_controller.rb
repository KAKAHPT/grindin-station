# frozen_string_literal: true

module StreamKit
  # /stream, on the phone: whoever signs in with Google or Discord types here the code the dock shows, and says yes. The
  # dock then opens as this person (StreamKit::Pairing), able to run the stream and nothing else.
  class ConnectionsController < ApplicationController
    layout "auth"
    rate_limit to: 20, within: 10.minutes, only: %i[show create], name: "codes", if: -> { params[:code].present? },
               with: -> { redirect_to stream_connect_path, alert: t("flash.alert.try_again_later") }

    # Without a code, the form; with one, who is asking.
    def show
      return if params[:code].blank?

      @pairing = Pairing.waiting_for(params[:code])
      flash.now[:alert] = t("stream_kit.connect.unknown") unless @pairing
    end

    def create
      pairing = Pairing.waiting_for(params[:code]) or
        return redirect_to(stream_connect_path, alert: t("stream_kit.connect.unknown"))

      yes = params[:answer] == "yes"
      pairing.answer!(yes ? current_user : nil)
      redirect_to stream_connect_path(done: yes ? "yes" : "no")
    end
  end
end
