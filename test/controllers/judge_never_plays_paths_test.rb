# frozen_string_literal: true

require "test_helper"

# Every way in refuses a judge as a player of the same event, and a player as its judge, with a plain message.
class JudgeNeverPlaysPathsTest < ActionDispatch::IntegrationTest
  setup do
    @organizer = event_organizers(:standard_organizer)
    @tournament = TournamentBuilder.build(players: 4, organizer: @organizer, state: :registration_open)
    @league = LeagueBuilder.build(players: 4, organizer: @organizer, state: :registration_open)
    @judge_user = User.create!(name: "Judge Player", email_address: "jp-#{SecureRandom.hex(3)}@example.com",
                               password: "password123", confirmed_at: Time.current)
  end

  test "tournament self-registration of a judge is refused with a message" do
    EventStaff.create!(event: @tournament, user: @judge_user, role: "judge")
    log_in @judge_user

    assert_no_difference -> { EventParticipant.count } do
      post tournament_event_participants_path(@tournament), params: { event_participant: { accepted_terms: "1" } }
    end
    assert_equal I18n.t("flash.alert.judge_of_event"), flash[:alert]
  end

  test "league sign-up of a judge is refused with a message" do
    EventStaff.create!(event: @league, user: @judge_user, role: "judge")
    log_in @judge_user

    assert_no_difference -> { EventParticipant.count } do
      post league_registration_path(@league), params: { accepted_terms: "1" }
    end
    assert_equal I18n.t("flash.alert.judge_of_event"), flash[:alert]
  end

  test "the organizer's Add player refuses a judge of the event" do
    EventStaff.create!(event: @tournament, user: @judge_user, role: "judge")
    log_in users(:organizer_user)

    assert_no_difference -> { EventParticipant.count } do
      post organizer_tournament_event_participants_path(@tournament),
           params: { mode: "email",
                     event_participant: { player_email: @judge_user.email_address, accepted_terms: "1" } }
    end
    assert_select "[data-errors]", text: /judge of this event/
  end

  test "the Staff tabs refuse a player of the event as judge" do
    EventParticipant.create!(event: @tournament, player: @judge_user.player, accepted_terms: true)
    EventParticipant.create!(event: @league, player: @judge_user.player, accepted_terms: true)
    log_in users(:organizer_user)
    message = I18n.t("activerecord.errors.models.event_staff.attributes.base.plays_in_event")

    assert_no_difference -> { EventStaff.count } do
      post organizer_tournament_staff_index_path(@tournament),
           params: { event_staff: { email_address: @judge_user.email_address, role: "judge" } }
      assert_includes flash[:alert], message
      post staff_organizer_league_path(@league),
           params: { event_staff: { email_address: @judge_user.email_address, role: "judge" } }
      assert_includes flash[:alert], message
    end
  end

  private

  def log_in(user)
    post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
  end
end
