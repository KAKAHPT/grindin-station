# frozen_string_literal: true

module Admin
  # /admin/formats: what is played in each multiplayer format, and which ones count for the metagame and have
  # leaderboards (FormatCounts). cEDH always does and has no switch.
  class FormatsController < BaseController
    def index
      @figures = FormatFigures.new
    end

    def update
      play, list = asked
      on = params.expect(:on) == "true"
      FormatCounts.set!(list, play, on)
      Audit.record("format_counts_changed", game_format: play, list: list.to_s, on: on)
      redirect_to admin_formats_path,
                  notice: t("admin.formats.#{on ? 'counts' : 'left_out'}.#{list}", name: helpers.play_label(play))
    end

    private

    def asked
      play = FormatCounts::OTHERS.find { |other| other == params[:id] }
      list = FormatCounts::LISTS.find { |name| name.to_s == params.expect(:list) }
      raise ActiveRecord::RecordNotFound unless play && list

      [play, list]
    end
  end
end
