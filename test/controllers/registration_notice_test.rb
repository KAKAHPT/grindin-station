# frozen_string_literal: true

require "test_helper"

# A successful registration is told in the notifications (the bell), not in a banner over the event page.
class RegistrationNoticeTest < ActionDispatch::IntegrationTest
  setup do
    @tournament = TournamentBuilder.build(players: 2, organizer: event_organizers(:standard_organizer),
                                          state: :registration_open)
    @tournament.update!(maximum_participants: 8)
    @user = User.create!(name: "Newcomer", email_address: "new-#{SecureRandom.hex(3)}@example.com",
                         password: "password123")
    sign_in_user(@user)
  end

  test "registering leaves a notification that links to the event, and no banner on the page" do
    post tournament_event_participants_path(@tournament), params: { event_participant: { accepted_terms: "1" } }
    follow_redirect!
    follow_redirect! if response.redirect?

    assert_select "[data-flash]", count: 0
    assert_equal ["registered"], @user.notifications.map(&:kind)

    get notifications_path
    assert_select "a[href=?]", play_event_path(@tournament.slug), text: "You are registered for #{@tournament.name}."
  end

  private

  def sign_in_user(user)
    post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
    follow_redirect! # the sign-in's own notice is shown and spent here
  end
end
