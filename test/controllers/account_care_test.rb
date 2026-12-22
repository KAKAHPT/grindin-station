# frozen_string_literal: true

require "test_helper"

# Accounts and staff (general review, 2026-12-22).
class AccountCareTest < ActionDispatch::IntegrationTest
  include RateLimitStore
  include ActionMailer::TestHelper

  def sign_in_as(user)
    post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
  end

  test "five e-mail or password changes in ten minutes; the rest of the profile is not counted" do
    user = users(:player_one)
    sign_in_as(user)

    with_memory_rate_limit_store do
      7.times { |n| patch account_path, params: { user: { name: "Name #{n}", email_address: user.email_address } } }
      assert_equal "Name 6", user.reload.name

      assert_enqueued_emails 5 do
        6.times do |n|
          patch account_path,
                params: { user: { email_address: "new-#{n}@example.com", current_password: "password123" } }
        end
      end
      assert_equal I18n.t("flash.alert.try_again_later"), flash[:alert]
      assert_equal "new-4@example.com", user.reload.unconfirmed_email
    end
  end

  test "a suspended organizer who judges elsewhere no longer names staff on their own events" do
    owner = users(:organizer_user)
    mine = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
    other = EventOrganizer.create!(user: users(:player_two), name: "Other")
    EventStaff.create!(event: TournamentBuilder.build(players: 4, organizer: other), user: owner, role: "judge")
    sign_in_as(owner)
    get organizer_tournament_staff_index_path(mine)
    assert_response :success

    event_organizers(:standard_organizer).update!(suspended_at: Time.current)
    get organizer_tournament_staff_index_path(mine)
    assert_redirected_to organizer_root_url
    assert_no_difference(-> { EventStaff.count }) do
      post organizer_tournament_staff_index_path(mine),
           params: { event_staff: { email_address: users(:player_three).email_address, role: "organizer" } }
    end
  end
end
