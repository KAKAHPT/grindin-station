# frozen_string_literal: true

module Authentication
  extend ActiveSupport::Concern

  RETURN_TO_MAX = 1000
  USER_AGENT_MAX = 500

  included do
    before_action :require_authentication
    helper_method :authenticated?
    helper_method :current_user
  end

  class_methods do
    def allow_unauthenticated_access(**)
      skip_before_action(:require_authentication, **)
    end
  end

  private

  def authenticated?
    resume_session
  end

  def require_authentication
    resume_session || request_authentication
  end

  def resume_session
    Current.session ||= find_session_by_cookie
  end

  def current_user
    resume_session&.user
  end

  # A session older than Session::LIFETIME, or of an account an admin blocked, is ended, whatever the cookie says.
  def find_session_by_cookie
    record = Session.find_by(id: cookies.signed[:session_id]) if cookies.signed[:session_id]
    return record unless record&.expired? || record&.user&.blocked?

    record.destroy
    cookies.delete(:session_id)
    nil
  end

  def request_authentication
    # Only a page one can open again: not a form's address, nor a piece of a page (the bell, a pop-up).
    page = request.get? && !turbo_frame_request? && !request.xhr?
    remember_return_to(page ? request.url : request.referer)
    redirect_to new_session_path
  end

  # Where signing in leads back to: a page of this site, never another one (url_from), and short enough for the
  # session's cookie. The sign-in links send the page they are on (SignInLinksHelper).
  def remember_return_to(address)
    address = (url_from(address.to_s) if address.to_s.length <= RETURN_TO_MAX)
    session[:return_to_after_authenticating] = address if address.present?
  end

  def after_authentication_url
    session.delete(:return_to_after_authenticating) || root_url
  end

  def start_new_session_for(user)
    user.sessions.create!(user_agent: short_user_agent, ip_address: request.remote_ip).tap do |session|
      Current.session = session
      cookies.signed[:session_id] = { value: session.id, httponly: true, same_site: :lax,
                                      expires: Session::LIFETIME }
      settle_push_device
    end
  end

  # The header arrives as bytes: cut as text, so an accented letter is never left in half.
  def short_user_agent
    request.user_agent.to_s.dup.force_encoding(Encoding::UTF_8).scrub("").first(USER_AGENT_MAX).presence
  end

  def terminate_session
    forget_push_device
    Current.session.destroy
    cookies.delete(:session_id)
  end
end
