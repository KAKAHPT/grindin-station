# frozen_string_literal: true

# POST /waitlist from the landing card. The answer is the same whether or not the e-mail was already on the list.
class WaitlistSignupsController < ApplicationController
  allow_unauthenticated_access
  rate_limit to: 5, within: 10.minutes, only: :create,
             with: -> { respond(WaitlistSignup.new, :too_many_requests, state: :limited) }

  FIELDS = %i[name email kind events_per_month players_per_event description].freeze

  def create
    signup = WaitlistSignup.new(params.expect(waitlist_signup: FIELDS))
    # Signed in, the request is for that account: approving looks for it by its e-mail.
    signup.email = current_user.email_address if authenticated?
    signup.save(context: :request)
    signup.errors.delete(:email, :taken)
    signup.errors.empty? ? respond(signup, :ok, state: :done) : respond(signup, :unprocessable_content)
  rescue ActiveRecord::RecordNotUnique
    respond(signup, :ok, state: :done)
  end

  private

  def respond(signup, status, state: nil)
    respond_to do |format|
      format.turbo_stream do
        render turbo_stream: turbo_stream.replace("waitlist", partial: "pages/waitlist",
                                                              locals: { signup: signup, state: state }),
               status: status
      end
      format.html { respond_without_turbo(state) }
    end
  end

  def respond_without_turbo(state)
    message = t("landing.waitlist.#{state || :invalid}")
    message = "#{message}. #{t('landing.waitlist.one_more_step')}" if state == :done && !authenticated?
    redirect_to root_path(locale: params[:locale], anchor: "waitlist"),
                (state == :done ? :notice : :alert) => message
  end
end
