# frozen_string_literal: true

# Sign in and Sign up links that bring the person back to the page they were on (owner's review, 2026-12-22: "Sign in
# to register" ended on the home page and the event was lost). Authentication#remember_return_to keeps the address.
module SignInLinksHelper
  AUTH_PAGES = %w[sessions registrations confirmations passwords].freeze

  def sign_in_path = new_session_path(locale: params[:locale], return_to: page_to_return_to)

  def sign_up_path = new_registration_path(locale: params[:locale], return_to: page_to_return_to)

  private

  # nil on the sign-in pages themselves, on the answer to a form, and on the home page (where one lands anyway).
  def page_to_return_to
    return if !request.get? || AUTH_PAGES.include?(controller_name) || request.path == root_path

    request.fullpath
  end
end
