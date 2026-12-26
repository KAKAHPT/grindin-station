# frozen_string_literal: true

module Organizer
  # Organizer mode → API (owner, 2026-12-26): the box to paste on their own site, with no key; and their key: asking for
  # it (by e-mail, or here while Admin → API lets them), making it once access was given, and changing it.
  class ApiKeysController < OrganizerController
    include ShownOnce

    require_organizer
    layout "application"
    before_action :needs_turbo, only: %i[create update]
    rate_limit to: 10, within: 10.minutes, only: %i[ask create update],
               with: -> { redirect_to organizer_api_path, alert: t("flash.alert.try_again_later") }

    def show = load_page

    def ask
      typed = { site: ApiKey.tidy_site(params[:site]), text: params[:text].to_s.strip }
      @problems = ApiKeys::Request.problems(**typed)
      return refuse(typed) if @problems.any?

      sent = ApiKeys::Request.new(current_organizer).ask!(**typed)
      redirect_to organizer_api_path, notice: (t("api_keys.site.asked") if sent)
    end

    # The first key; one pressed twice, or on an old page, changes nothing.
    def create = make("api_key_created") { |key| !key.made? }

    # Another key: the one in use stops at once.
    def update = make("api_key_changed", &:made?)

    private

    # The form again, with what was typed.
    def refuse(typed)
      @site, @text = typed.values
      load_page
      render :show, status: :unprocessable_content
    end

    def make(action)
      key = current_organizer.api_key
      token = key&.with_lock { key.make! if yield(key) }
      return redirect_to(organizer_api_path, alert: t("api_keys.site.changed_meanwhile")) unless token

      Audit.record(action, subject: key, name: key.name)
      load_page
      show_once token, title: t("api_keys.made.own"), refresh: ["api_key_card", "organizer/api_keys/key"]
    end

    def load_page
      @box = ApiKeys::Box.new(current_organizer, params[:box], locale: I18n.locale)
      @key = current_organizer.api_key
      @request = ApiKeys::Request.new(current_organizer)
    end
  end
end
