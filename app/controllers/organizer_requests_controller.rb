# frozen_string_literal: true

# /organize: someone with an account asks to organize, and reads here where the request stands. A site admin decides on
# /admin/organizers. One request per account, sent again 30 days after a no (WaitlistSignup#ask).
class OrganizerRequestsController < ApplicationController
  FIELDS = %i[kind events_per_month players_per_event description].freeze

  layout "application"

  rate_limit to: 5, within: 10.minutes, only: :create, by: -> { current_user.id },
             with: -> { redirect_to organizer_request_path, alert: t("flash.alert.try_again_later") }

  before_action :load_request

  def show; end

  def create
    return redirect_to(organizer_request_path) unless @state == "form"

    answers = params.expect(organizer_request: FIELDS)
    # Sent twice at the same moment, the first one is the request.
    if @signup.ask(current_user, answers) || WaitlistSignup.of(current_user)&.pending?
      redirect_to organizer_request_path
    else
      render :show, status: :unprocessable_content
    end
  rescue ActiveRecord::RecordNotUnique
    redirect_to organizer_request_path
  end

  private

  def load_request
    return redirect_to(organizer_root_path(locale: params[:locale])) if current_user.organizer?

    @signup = WaitlistSignup.of(current_user) || WaitlistSignup.new
    @state = request_state
  end

  # An organizer account that is still there was taken away: only the admins give it back.
  def request_state
    return "removed" if current_user.event_organizer
    return "waiting" if @signup.persisted? && @signup.pending?

    @signup.ask_again_at ? "declined" : "form"
  end

  # The sign-in card says why it came up, in the visitor's language: this runs before the page's own is set.
  # super redirects, so the next page shows it.
  def request_authentication
    switch_locale do
      super
      flash[:notice] = t("organizer_requests.sign_in_first") # rubocop:disable Rails/ActionControllerFlashBeforeRender
    end
  end
end
