# frozen_string_literal: true

class ApplicationController < ActionController::Base
  # A short notice under the bell for a few seconds (notifications/_bell), never stored; confirmations of what a
  # player does go there, not in a banner (owner, 2026-12-08). Errors, sign-in and e-mail, Organizer mode and admin
  # keep the banner (notice / alert).
  add_flash_types :bell_notice
  include Authentication
  include PushDevice

  # Modal-style pages render inside the modal frame when requested by it, else as a full page.
  layout -> { turbo_frame_request_id == "modal" ? "modal" : "modal_page" }, only: %i[new edit]

  before_action :refuse_zero_bytes, :forget_malformed_page
  before_action :set_request_context
  around_action :switch_locale

  unless Rails.env.production?
    around_action :n_plus_one_detection

    def n_plus_one_detection
      Prosopite.scan
      yield
    ensure
      Prosopite.finish
    end
  end

  # The request path for error and audit records, with a bearer token in it (the password reset link) hidden.
  def self.redacted_path(request)
    token = request.path_parameters[:token].to_s
    token.empty? ? request.path : request.path.sub(token, "[FILTERED]")
  end

  private

  # An event's pages set Time.zone to the event's (PublicEvent, OrganizerController). The thread always gets back the
  # one it had, also after a rescue_from handler, which runs outside the callbacks. The same for the language: a refusal
  # answered by a rescue_from handler is in the page's own language (2026-12-23: it came in English).
  def process_action(*) = I18n.with_locale(I18n.locale) { Time.use_zone(Time.zone) { super } }

  # A piece made for a dialog (a player's path) asked for as a page of its own, as a new tab does: it has no layout.
  def opened_as_page? = request.headers["Sec-Fetch-Dest"] == "document"

  # The database cannot hold a zero byte: a bad address or form, answered as one.
  def refuse_zero_bytes
    raise ActionController::BadRequest, "Zero byte in a parameter" if zero_byte?(request.parameters)
  end

  # ?page[]=1, ?locale[a]=x or a page number no list can have: as if it was not there.
  def forget_malformed_page
    %i[page locale].each do |name|
      value = params[name]
      params.delete(name) if value.is_a?(Array) || value.is_a?(ActionController::Parameters) || value.to_s.length > 9
    end
  end

  def zero_byte?(value)
    case value
    when String then value.include?("\0")
    when Array then value.any? { |item| zero_byte?(item) }
    when Hash then value.any? { |key, item| zero_byte?(key.to_s) || zero_byte?(item) }
    end
  end

  def set_request_context
    Current.ip_address = request.remote_ip
    Current.request_id = request.request_id
    Current.request_path = self.class.redacted_path(request)
  end

  # Locale: ?locale= (which is also remembered), else the locale cookie, else the default (English). The browser's
  # language is not followed: everyone enters in English and picks PT or ES in the top bar (owner, 2026-11-24).
  # TODO(user locale): the user's saved preference (users.locale) takes priority here once the column exists.
  # process_action puts the thread's own language back.
  def switch_locale
    locale = available_locale(params[:locale])
    if locale
      remember_locale(locale)
    else
      locale = available_locale(cookies[:locale]) || I18n.default_locale
    end
    I18n.locale = locale
    yield
  end

  def remember_locale(locale)
    return if cookies[:locale] == locale.to_s

    cookies[:locale] = { value: locale.to_s, expires: 1.year, httponly: true, same_site: :lax }
    push_device&.update_columns(locale: locale.to_s) # rubocop:disable Rails/SkipsModelValidations
  end

  def available_locale(value)
    I18n.available_locales.find { |locale| locale.to_s == value.to_s }
  end
end
